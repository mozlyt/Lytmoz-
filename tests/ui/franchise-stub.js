// Franchise managers stub (Partners & Franchises > Franchises, Social Media > Requests from franchises), for browser
// checks only. Loaded after owner-stub, gs-stub, wave3-stub, partners-data-stub and work-stub: it answers the new
// functions (fm_franchises, fm_set_manager), adds MOZLYT's marketing requests to the Work Router stand-in, and plays the
// MOZLYT door for the new parts. The rules themselves are tested in tests/db/franchise_managers_test.sql.
(function(){
var orig=window.supabase.createClient;
function ago(h){return new Date(Date.now()-h*3600000).toISOString()}
function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
var PEOPLE=[{id:'u1',name:'Mensah Augustus',owner:true},{id:'s1',name:'Ama Mensah',owner:false},{id:'s2',name:'Kofi Boateng',owner:false},{id:'s4',name:'Chy Okafor',owner:false}];
var GH='00000000-0000-0000-0000-00000000ff01', NG='00000000-0000-0000-0000-00000000ff02';
var REQ=[{id:3,title:'Advertising for your recruit link · MOZLYT GH',service:'Advertising for your recruit link',franchise:'MOZLYT GH',country:'GH',what_to_promote:'My recruit link: https://mozlyt.com/seller.html?ref=19285D',budget_note:'About 300 a month, start next week',status:'new',quote:null,created_at:ago(0.4),franchise_id:GH},
         {id:2,title:'Launch campaign · MOZLYT GH',service:'Launch campaign',franchise:'MOZLYT GH',country:'GH',what_to_promote:'Our franchise shop in Accra',budget_note:'',status:'quoted',quote:'GH₵600: 2 weeks of posts and one boosted video',created_at:ago(26),franchise_id:GH}];
var FR=[{id:41,name:'MOZLYT GH',code:'MOZLYT-19285D',country:'GH',status:'active',business:'mozlyt',business_name:'MOZLYT',ref:GH,contact:'Kojo',phone:'0538729743',email:null,seen_at:ago(0.1),created_at:ago(300),manager_id:null,manager:null,jobs_missing:[],
          work:[{id:901,title:REQ[0].title,status:'new',label:'Franchise marketing requests',app_no:59,app:'Social Media',link:'socialmedia',assignee:null,opened_at:REQ[0].created_at,overdue:false},
                {id:902,title:'MOZLYT GH',status:'pending',label:'Franchise stock orders',app_no:19,app:'Sales',link:'sl',assignee:null,opened_at:ago(30),overdue:true}]},
        {id:42,name:'MOZLYT NG Lekki',code:'MOZLYT-A11',country:'NG',status:'paused',business:'mozlyt',business_name:'MOZLYT',ref:NG,contact:'Ngozi',phone:'',email:null,seen_at:ago(0.1),created_at:ago(100),manager_id:'s2',manager:'Kofi Boateng',jobs_missing:['Posts, videos and campaigns'],work:[]}];
var cards=[{id:901,business:'mozlyt',business_name:'MOZLYT',part:'marketing',label:'Franchise marketing requests',kind:'content',app_no:59,source_id:'3',title:REQ[0].title,status:'new',amount:null,open:true,opened_at:REQ[0].created_at,due_at:new Date(Date.now()+23*3600000).toISOString(),assigned_to:null,assignee:null,escalation:0,mine:false,overdue:false}];
var hist={901:[{at:REQ[0].created_at,event:'arrived',detail:{}}]};
window.__FR=FR; window.__CARDS=cards;
var MKPART={business:'mozlyt',name:'MOZLYT',part:'marketing',label:'Franchise marketing requests',kind:'content',app_no:59,app_name:'Social Media',id_field:'id',
  show:[['franchise','Franchise'],['country','Country'],['service','What they need'],['what_to_promote','What to promote'],['budget_note','Budget or timing'],['quote','Quote sent'],['note','Note to the franchise']],
  actions:[{key:'quote',label:'Send the quote',changes:true,args:{p_id:{type:'int',from:'id'},p_quote:{type:'text',max:1000,label:'Quote: price and what it covers'}}},
           {key:'set',label:'Update the request',changes:true,args:{p_id:{type:'int',from:'id'},p_status:{type:'choice',choices:['running','done','declined'],label:'Move to'},p_note:{type:'text',max:500,optional:true,label:'Note to the franchise (needed to decline)'}}}]};
function view(c){var x=Object.assign({},c); x.mine=c.assigned_to===(window.__ME||'u1'); return x;}
function syncFr(){ FR.forEach(function(f){ f.work.forEach(function(w){ var c=cards.filter(function(x){return x.id===w.id})[0]; if(c){w.assignee=c.assignee;w.status=c.status;} }); f.work=f.work.filter(function(w){var c=cards.filter(function(x){return x.id===w.id})[0]; return !c||c.open;}); }); }
var F={
 fm_franchises:function(){ syncFr(); return ok({can_pick:true,owner:true,businesses:[{business:'mozlyt',name:'MOZLYT',part:'franchises',can_refresh:true}],franchises:JSON.parse(JSON.stringify(FR)),people:PEOPLE}); },
 fm_set_manager:function(a){ var f=FR.filter(function(x){return x.id===a.partner_id_})[0], p=PEOPLE.filter(function(x){return x.id===a.person_})[0], moved=0;
   f.manager_id=p?p.id:null; f.manager=p?p.name:null; f.jobs_missing=[];
   if(p) cards.forEach(function(c){ if(c.open&&!c.assigned_to){ c.assigned_to=p.id; c.assignee=p.name; moved++; hist[c.id].push({at:new Date().toISOString(),event:'assigned',who:'Mensah Augustus',detail:{why:'New manager of '+f.name}}); } });
   if(p) f.work.forEach(function(w){ if(!w.assignee) { w.assignee=p.name; } });
   return ok({ok:true,moved:moved,ref:f.ref,business:'mozlyt',manager:p?p.name:null}); }
};
window.__BRIDGE2=[];
var ofetch=window.fetch;
window.fetch=function(u,o){
  if(String(u).indexOf('/functions/v1/biz-bridge')<0) return ofetch.apply(this,arguments);
  var b=JSON.parse(o.body), res;
  if(b.business!=='mozlyt'||(b.part!=='marketing'&&b.part!=='franchises')) return ofetch.apply(this,arguments);
  window.__BRIDGE2.push(b);
  if(b.part==='franchises') res=b.action==='list'?[200,{data:FR.map(function(f){return {id:f.ref,name:f.name,status:f.status,country:f.country}}),business:'mozlyt',name:'MOZLYT'}]:[200,{data:{franchise_id:b.args.p_franchise,manager:b.args.p_name||null},business:'mozlyt',name:'MOZLYT'}];
  else if(b.action==='list') res=[200,{data:REQ,business:'mozlyt',name:'MOZLYT'}];
  else { var r=REQ.filter(function(x){return String(x.id)===String(b.item)})[0], c=cards.filter(function(x){return x.source_id===String(b.item)})[0];
    if(b.action==='quote'){ if(!b.args.p_quote||b.args.p_quote.length<5) res=[400,{error:'Write the quote: the price and what it covers.'}]; else { r.status='quoted'; r.quote=b.args.p_quote; if(c){c.status='quoted';c.open=false;c.closed_at=new Date().toISOString();hist[c.id].push({at:c.closed_at,event:'action',who:'Ama Mensah',detail:{action:'quote'}});} res=[200,{data:{id:r.id,status:'quoted',quote:r.quote},business:'mozlyt',name:'MOZLYT'}]; } }
    else res=[400,{error:'A request that is '+r.status+' cannot be marked '+b.args.p_status+'.'}]; }
  return Promise.resolve(new Response(JSON.stringify(res[1]),{status:res[0],headers:{'Content-Type':'application/json'}}));
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c);
 c.rpc=function(n,a){ a=a||{};
   if(F[n]){ (window.__RPC=window.__RPC||[]).push([n,a]); return F[n](a); }
   if(n==='bz_who') return orpc(n,a).then(function(r){ var d=r.data||{}; d.parts=(d.parts||[]).concat([MKPART]); return {data:d,error:null}; });
   if(n==='wr_queue'&&a.app_no_===59){ var v=a.view_, me=window.__ME||'u1'; return ok(cards.filter(function(c){ return v==='mine'?c.open&&c.assigned_to===me:v==='open'?c.open&&!c.assigned_to:v==='team'?c.open:v==='done'?!c.open:false; }).map(view)); }
   if(n==='wr_stats'&&a.app_no_===59){ var me2=window.__ME||'u1'; return ok({mine:cards.filter(function(c){return c.open&&c.assigned_to===me2}).length,unassigned:cards.filter(function(c){return c.open&&!c.assigned_to}).length,overdue:0,escalated:0,done_today:cards.filter(function(c){return !c.open}).length,first_action_minutes:null}); }
   if(n==='wr_history'&&hist[a.card_]) return ok(hist[a.card_]);
   if(n==='wr_take'){ var cc=cards.filter(function(x){return x.id===a.card_})[0]; if(cc){ cc.assigned_to=window.__ME||'u1'; cc.assignee='Mensah Augustus'; return ok(view(cc)); } }
   return orpc(n,a); };
 return c;
};
})();
