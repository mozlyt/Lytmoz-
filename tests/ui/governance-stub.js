(function(){
var orig=window.supabase.createClient, now=Date.now(), iso=function(m){return new Date(now+m*60000).toISOString()};
function qq(data){var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:data,error:null}).then(res,rej)}; return function(){return p}; }, apply:function(){return p}}); return p;}
var people=[{id:'u1',name:'Mensah Augustus',role:'admin'},{id:'s1',name:'Ama Mensah',role:'staff'},{id:'s2',name:'Kofi Boateng',role:'staff'},{id:'s3',name:'Esi Owusu',role:'staff'},{id:'s4',name:'Chy Okafor',role:'staff'}];
var apps=[];var names=['Owner / Founder','Board of Directors','CEO & Executive Management','Departments & Teams','Recruitment','Time Off'];
for(var i=1;i<=79;i++) apps.push({app_no:i,app_key:'a'+i,name:names[i-1]||('Application '+i),department:i<10?'Governance & Human Resources':i<18?'Projects & Services':'Intelligence & System Control',is_enabled:i!==18,disabled_reason:i===18?'Incident review':null});
var TB={profiles:people,departments:[{id:1,name:'Tech',section_key:'management',parent_id:null,head:'s2',is_active:true},{id:2,name:'Finance',section_key:null,parent_id:null,head:null,is_active:true},{id:3,name:'Web Studio',section_key:null,parent_id:1,head:null,is_active:true}],gov_applications:apps,
 governance_sections:[{key:'board',name:'Board',sort:3,is_active:true},{key:'management',name:'Management',sort:6,is_active:true}],
 teams:[{id:1,name:'Sales Team',department_id:1,leader:'s3',is_active:true},{id:2,name:'Dev Team',department_id:3,leader:null,is_active:true}],
 department_members:[{department_id:1,profile_id:'s2'},{department_id:1,profile_id:'s3'}],team_members:[{team_id:1,profile_id:'s3'}],
 gov_application_units:[{app_no:6,section_key:null,department_id:1,team_id:null}],
 staff:[{profile_id:'s1',status:'active'},{profile_id:'s2',status:'active'},{profile_id:'s3',status:'active'},{profile_id:'s4',status:'active'}],
 hq_dc_folders:[{id:1,name:'Policies',access:'staff',active:true},{id:2,name:'Board papers',access:'owner',active:true}],
 gov_access_reviews:[{id:3,started_at:iso(-30),finished_at:null},{id:2,started_at:iso(-60*24*50),finished_at:iso(-60*24*50+30),note:'October review'}],
 gov_access_review_items:[{id:11,review_id:3,kind:'admin_role',ref_id:1,profile_id:'s2',label:'Admin: people · Finance',decision:null},{id:12,review_id:3,kind:'admin_role',ref_id:2,profile_id:'s4',label:'Admin: security',decision:'keep'}],
 gov_admin_roles:[{id:1,profile_id:'s2',capability:'people',department_id:2,app_no:null,ends_at:iso(60*24*30),granted_at:iso(-60),revoked_at:null},{id:2,profile_id:'s4',capability:'security',department_id:null,app_no:null,ends_at:iso(60*24*90),granted_at:iso(-120),revoked_at:null},{id:3,profile_id:'s1',capability:'audit',department_id:null,app_no:null,ends_at:iso(60*24*5),granted_at:iso(-900),revoked_at:iso(-30)}],
 gov_security_events:[{id:3,at:iso(-5),actor:'s3',actor_tier:6,event:'grant.add',outcome:'denied',severity:'warning',target_profile:'s2',reason:'outside administrative reach'},{id:2,at:iso(-40),actor:'u1',actor_tier:0,event:'admin_role.grant',outcome:'allowed',severity:'warning',target_profile:'s2',reason:'HR for Finance'},{id:1,at:iso(-90),actor:'s4',actor_tier:3,event:'sessions.revoke',outcome:'allowed',severity:'warning',target_profile:'s1',reason:'lost phone'}]};
var RR={gov_security_overview:{sessions:{active:5,people:4,devices:3,idle_30d:1},denied_24h:2,critical_7d:0,admin_roles:2,admin_roles_ending_7d:0,grants_ending_7d:1,sensitive_holders:3,pending_approvals:1,apps_disabled:1,my_tier:0},
 gov_admin_code_status:{require:false,admins:[{profile_id:'s2',name:'Kofi Boateng',roles:1,has_code:true},{profile_id:'s4',name:'Chy Okafor',roles:1,has_code:false}]},
 gov_trail_check:{ok:true,checked_at:iso(-1),checks:[{key:'append_only',label:'The security log cannot be changed or deleted',missing:0},{key:'role_grant',label:'Every admin role given is in the log',missing:0}]},
 bz_overview:{businesses:[{key:'mozlyt',name:'MOZLYT',enabled:true,version:2,has_key:true,has_public_key:true,parts:[{part:'orders',label:'Orders',app_no:19,app_name:'Sales',kind:'sale',open:3}]}],recent:[],kinds:[]},
 gov_my_approvals:[{id:11,kind:'exception',title:'Exception: allow finance.view',requester:'Kofi Boateng',step:2,rule:'owner',created_at:iso(-180)}],
 gov_sessions:[{id:'x1',profile_id:'u1',name:'Mensah Augustus',tier:0,created_at:iso(-300),last_active:iso(-1),aal:'aal2',device:'Android Chrome',ip:'102.176.1.2'},{id:'x2',profile_id:'s1',name:'Ama Mensah',tier:6,created_at:iso(-900),last_active:iso(-20),aal:'aal1',device:'iPhone Safari',ip:'102.176.1.9'}]};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 c.from=function(t){ return TB[t]?qq(TB[t]):ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]);
   if(RR[n]!==undefined) return Promise.resolve({data:RR[n],error:null});
   if(/^gov_/.test(n)){ if(window.__GOVERR) return Promise.resolve({data:{ok:false,error:'That person is outside what you may administer.'},error:null}); return Promise.resolve({data:{ok:true,id:9,ended:2},error:null}); }
   return orpc(n,a); };
 return c;
};
})();
