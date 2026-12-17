// Stage 3 stub: governance sections (PR #122). Wraps owner-stub.js. window.__ROLE='staff' before load = staff view.
(function(){
var orig=window.supabase.createClient, now=Date.now(), iso=function(m){return new Date(now+m*60000).toISOString()};
function qq(data){var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){return qq(Array.isArray(data)?(data[0]||null):data)}; return function(){return p}; }, apply:function(){return p}}); return p;}
var LV=[{level:1,name:'Organization Governance'},{level:2,name:'Executive Management'},{level:3,name:'Department Management'},{level:4,name:'Team Management'},{level:5,name:'Employees and Team Members'}];
var POS=[{id:1,title:'Chief Executive Officer',code:'ceo',level:2,department_id:null,team_id:null,reports_to_position_id:null,is_active:true,section_key:'executives',summary:'Leads daily operations.',responsibilities:'Run daily operations\nReport to the owner monthly',authority:'Approves spending up to GHS 5,000',max_holders:1},
 {id:2,title:'Board Chair',code:'board_chair',level:1,department_id:null,is_active:true,section_key:'board',responsibilities:'Chair board meetings',max_holders:1},
 {id:3,title:'Board Member',code:'board_member',level:1,department_id:null,is_active:true,section_key:null,responsibilities:'',max_holders:5},
 {id:4,title:'Head of Tech',code:'head_tech',level:3,department_id:1,is_active:true,section_key:'management',responsibilities:'Lead the Tech department',max_holders:1},
 {id:5,title:'Web Developer',code:'web_dev',level:5,department_id:1,reports_to_position_id:4,is_active:true,section_key:'workforce',responsibilities:'Build client websites',max_holders:3},
 {id:6,title:'CRM Officer',code:null,level:5,department_id:2,is_active:true,section_key:null,responsibilities:'',max_holders:1}];
var DEP=[{id:1,name:'Tech',head:'s2',section_key:'management'},{id:2,name:'Sales',head:'s4',section_key:null},{id:3,name:'Operations',head:null,section_key:null}];
var SECS=[['founder','Founder',1,1],['ownership','Ownership',1,1],['board','Board',1,1],['directors','Directors',1,2],['executives','Executives',2,2],['management','Management',3,3],['administration','Administration',3,5],['supervision','Supervision',4,4],['workforce','Workforce / Labor',5,5]];
var ASG=[{position_id:1,profile_id:'s2',is_acting:false,starts_on:'2026-01-01',ends_on:null},{position_id:4,profile_id:'s2',is_acting:true,starts_on:'2026-02-01',ends_on:null},{position_id:5,profile_id:'s1',is_acting:false,starts_on:'2026-03-01',ends_on:null}];
function holders(id){return ASG.filter(function(a){return a.position_id===id}).map(function(a){return{profile_id:a.profile_id,acting:a.is_acting,since:a.starts_on,until:a.ends_on}})}
function list(){return SECS.map(function(s,i){var ps=POS.filter(function(p){return p.section_key===s[0]&&p.is_active});return{key:s[0],name:s[1],description:s[1]+' section.',sort:i+1,active:true,levels:[s[2],s[3]],departments:DEP.filter(function(d){return d.section_key===s[0]}).length,positions:ps.length,filled:ps.filter(function(p){return holders(p.id).length}).length}})}
function one(k){var s=SECS.filter(function(x){return x[0]===k})[0]; if(!s) return null; return{section:{key:s[0],name:s[1],description:s[1]+' section.',active:true,levels:[s[2],s[3]]},
 departments:DEP.filter(function(d){return d.section_key===k}).map(function(d){return{id:d.id,name:d.name,head:d.head,active:true,teams:d.id===1?[{id:1,name:'Web',leader:'s1',active:true}]:[]}}),
 positions:POS.filter(function(p){return p.section_key===k}).map(function(p){return{id:p.id,title:p.title,code:p.code,level:p.level,department_id:p.department_id,team_id:null,reports_to:p.reports_to_position_id||null,active:true,max_holders:p.max_holders,summary:p.summary||null,holders:holders(p.id)}})}}
var LOG=[{id:7,event:'structure.classify',scope:{kind:'position',id:1},before:{section:null},after:{section:'executives'},reason:'CEO is the executive office',created_at:iso(-60)}];
var GRANTS=[{permission:'finance.view',position_id:1,department_id:null,profile_id:null,deny:false}];
var PERMS=[{key:'finance.view',description:'See finance figures'}];
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 var TB={profiles:window.__ROLE?[{id:'u1',name:'Ama Mensah',role:'staff'}]:undefined,positions:POS,departments:DEP,org_levels:LV,gov_security_events:LOG,position_assignments:ASG.map(function(a){return{position_id:a.position_id,profile_id:a.profile_id,ends_on:a.ends_on}}),permission_grants:GRANTS,org_permissions:PERMS};
 c.from=function(t){ window.__FROM=(window.__FROM||[]).concat([t]); return TB[t]?qq(TB[t]):ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]);
   if(n==='my_workspace'&&window.__ROLE) return Promise.resolve({data:{positions:[],permissions:[],departments:[],teams:[]},error:null});
   if(n==='my_org_role') return Promise.resolve({data:window.__ROLE||'owner',error:null});
   if(n==='gs_sections') return window.__GSOFF?Promise.resolve({data:null,error:{message:'Could not find the function public.gs_sections in the schema cache',code:'PGRST202'}}):Promise.resolve({data:list(),error:null});
   if(n==='gs_section') return Promise.resolve({data:one(a.key_),error:null});
   if(n==='gs_classify'){ if(window.__GSERR) return Promise.resolve({data:null,error:{message:'level 5 does not fit section board (1-1)'}});
     var arr=a.kind_==='position'?POS:DEP, it=arr.filter(function(x){return x.id===a.id_})[0], from=it.section_key; it.section_key=a.section_||null;
     LOG.unshift({id:LOG.length+10,event:'structure.classify',scope:{kind:a.kind_,id:a.id_},before:{section:from},after:{section:a.section_||null},reason:a.reason_,created_at:new Date().toISOString()});
     return Promise.resolve({data:{kind:a.kind_,id:a.id_,from:from,to:a.section_||null},error:null}); }
   return orpc(n,a); };
 return c;
};
})();
