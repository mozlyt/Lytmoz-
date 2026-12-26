// In-memory stand-in for the App 22 database functions and the ai-build / platform-connect functions, for browser
// checks only (rules are tested in tests/db and tests/edge).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'w1':'u1';
var names={u1:'Mensah Augustus',w1:'Ama Mensah'};
function ago(h){return new Date(Date.now()-h*3600000).toISOString()}
function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
var Q=[['business_name','Business name','text',[],1],['business_about','What does the business do?','long',[],1],['purpose','What should the website achieve?','multi',['Bring in enquiries','Sell services','Show our work','Take booking requests','Share information','Build trust'],1],
 ['audience','Who are the customers?','long',[],1],['location','Where is the business?','text',[],0],['pages','Which pages are needed?','multi',['Home','About','Services','Products','Gallery','Pricing','Testimonials','FAQ','Blog','Contact','Booking'],1],
 ['features','Which features are needed?','multi',['Contact form','WhatsApp button','Booking request','Map','Newsletter sign-up','Price list','Photo gallery','Blog','Several languages'],0],
 ['style','How should it look and feel?','choice',['Clean and minimal','Bold and colourful','Warm and friendly','Luxury and elegant','Corporate and professional'],1],['colours','Brand colours','text',[],0],
 ['references','Websites they like, and why','long',[],0],['content_ready','Is the text and photos ready?','choice',['Yes, all of it','Some of it','No, Lytmoz should draft it'],1],['contact','Contact details to show','long',[],1],
 ['domain','Domain name, if they have one','text',[],0],['extra','Anything else','long',[],0]].map(function(q){return {key:q[0],label:q[1],type:q[2],options:q[3],required:!!q[4],help:null}});
var P=[
 {id:1,kind:'website',mode:'create',name:'Ama Bakes',slug:'ama-bakes',status:'planning',client:'Ama Bakes',client_id:'c1',project:'Bakery website',project_id:9,answers:{business_name:'Ama Bakes'},spec:null,builds:[],history:[{kind:'created',who:'Ama Mensah',at:ago(5)}],created_at:ago(5),updated_at:ago(5)},
 {id:2,kind:'website',mode:'connect',name:'Kofi Tours',slug:'kofi-tours',status:'connecting',client:'Kofi Tours',connected_url:'https://kofitours.com',verify_token:'lytmoz-0123456789abcdef0123456789abcdef',tech:{},pages:[],check:null,history:[{kind:'created',who:'Ama Mensah',at:ago(3)}],created_at:ago(3),updated_at:ago(3)},
 {id:3,kind:'website',mode:'connect',name:'Esi Catering',slug:'esi-catering',status:'connected',client:'Esi Catering',connected_url:'https://esicatering.com',verified_at:ago(30),verify_token:'lytmoz-ffffffffffffffffffffffffffffffff',
  tech:{platform:'wordpress',title:'Esi Catering | Accra',blog:{type:'wordpress'},shop:{type:'woocommerce'},sitemap:true},pages:['https://esicatering.com/','https://esicatering.com/menu/','https://esicatering.com/blog/'],
  check:{failed:0,warned:0,at:ago(2),results:[{check:'Site reachable',level:'ok',detail:'Answered 200 in 380 ms'},{check:'Ownership verified',level:'ok',detail:'The Lytmoz verification tag is on the home page'}]},history:[{kind:'verified',who:null,at:ago(30)}],created_at:ago(40),updated_at:ago(2)}];
var nid=10, nb=500, gets=0; window.__WB={P:P};
function pf(id){return P.filter(function(p){return p.id===id})[0]}
function ev(p,k,note){p.history.unshift({kind:k,who:names[ME],note:note||null,at:new Date().toISOString()});p.updated_at=new Date().toISOString()}
function row(p){return {id:p.id,kind:p.kind,mode:p.mode,name:p.name,slug:p.slug,status:p.status,client:p.client||null,project:p.project||null,project_id:p.project_id||null,connected_url:p.connected_url||null,
  public_url:p.mode==='connect'?p.connected_url:p.status==='live'?'https://lytmoz.com/site/?p='+p.slug:null,check_state:null,verified_at:p.verified_at||null,tech:p.tech||{},pages:(p.pages||[]).length,created_at:p.created_at,updated_at:p.updated_at}}
var GOOD='<!DOCTYPE html><html lang="en"><head><title>Ama Bakes</title></head><body><h1>Ama Bakes</h1></body></html>';
var F={
 pf_who:function(){ if(window.__WBERR) return err('Could not find the function public.pf_who without parameters in the schema cache'); return ok({view:true,websites:!window.__WBVIEW,marketplaces:!staff,generate:!window.__WBVIEW,owner:!staff}); },
 pf_list:function(a){ var q=(a.q_||'').toLowerCase(); return ok(P.filter(function(p){return !q||(p.name+' '+(p.client||'')).toLowerCase().indexOf(q)>=0}).map(row)); },
 pf_get:function(a){ var p=pf(a.pid); if(!p) return err('Platform not found.'); gets++;
   (p.builds||[]).forEach(function(b){ if(b.status==='running'&&b.seen++>=1){b.status='ready';} });
   return ok({platform:row(p),answers:p.answers||{},settings:{},can_manage:!window.__WBVIEW,verify_token:window.__WBVIEW?null:p.verify_token,questions:Q,
     spec:p.spec,specs:p.spec?p.spec.version:0,builds:(p.builds||[]).slice().reverse().map(function(b){return {id:b.id,title:p.name,status:b.status,created_at:b.at,error:null,share:!!b.share,client_response:b.resp||null,provider:b.provider||null,response_note:b.note||null,approved:p.approved===b.id,live:p.live===b.id,check:b.check||null}}),
     last_connection_check:p.check||null,page_list:(p.pages||[]).map(function(u){return {url:u,title:null,last_seen_at:ago(1)}}),history:p.history}); },
 pf_choices:function(){ return ok({clients:[{id:'c1',name:'Ama Bakes'},{id:'c2',name:'Kofi Tours'}],projects:[{id:9,name:'Bakery website',client_id:'c1'}]}); },
 pf_create:function(a){ var f=a.f; if(f.mode==='connect'&&!/\./.test(f.url||'')) return err('That address does not look right. Use the full address, for example https://mybusiness.com');
   var p={id:++nid,kind:'website',mode:f.mode,name:f.name,slug:f.slug||f.name.toLowerCase().replace(/[^a-z0-9]+/g,'-'),status:f.mode==='connect'?'connecting':'planning',client:f.client_id==='c1'?'Ama Bakes':f.client_id==='c2'?'Kofi Tours':null,project_id:f.project_id?+f.project_id:null,
     connected_url:f.mode==='connect'?'https://'+f.url.replace(/^https?:\/\//,'').toLowerCase():null,verify_token:f.mode==='connect'?'lytmoz-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa':null,answers:{},builds:[],tech:{},pages:[],history:[],created_at:new Date().toISOString(),updated_at:new Date().toISOString()};
   ev(p,'created'); P.push(p); window.__CREATED=f; return ok(p.id); },
 pf_answers_save:function(a){ var p=pf(a.pid), c={}; Object.keys(a.a).forEach(function(k){var v=a.a[k]; if(Array.isArray(v)?v.length:v) c[k]=v;}); p.answers=c; ev(p,'answers'); return ok(true); },
 pf_spec_build:function(a){ var p=pf(a.pid), miss=Q.filter(function(q){return q.required&&!(q.key in p.answers)}).map(function(q){return q.label});
   if(miss.length) return err('Answer these first: '+miss.join(', '));
   p.spec={id:1,version:(p.spec?p.spec.version:0)+1,by:names[ME],created_at:new Date().toISOString(),notes:a.notes_,brief:'Website for '+p.answers.business_name+'.\n\nPages (in this order):\n- Home: Headline and call to action',
     spec:{pages:p.answers.pages.map(function(x){return {name:x}}),features:p.answers.features||[],style:{look:p.answers.style,colours:p.answers.colours||null}}};
   p.status='spec_ready'; ev(p,'spec',a.notes_); return ok(1); },
 pf_link_build:function(a){ var p=pf(a.pid); if(a.build_id_===999) return err('Link a prototype you made.'); p.builds.push({id:a.build_id_,status:'running',seen:0,at:new Date().toISOString()}); p.status='building'; ev(p,'build_linked'); return ok(true); },
 pf_check_build:function(a){ var p=pf(a.pid), b=p.builds.filter(function(x){return x.id===a.build_id_})[0];
   b.check=b.id===501?{failed:1,warned:1,at:new Date().toISOString(),results:[{check:'Facts confirmed',level:'fail',detail:'2 [confirm: …] placeholders still need the client\'s facts'},{check:'Draft label',level:'warn',detail:'removed when published'},{check:'Works on phones',level:'ok',detail:'Has a viewport tag'}]}
     :{failed:0,warned:1,at:new Date().toISOString(),results:[{check:'Facts confirmed',level:'ok',detail:'No [confirm: …] placeholders left'},{check:'Draft label',level:'warn',detail:'removed when published'}]};
   p.status='in_review'; ev(p,'checked'); return ok({failed:b.check.failed}); },
 pf_approve:function(a){ var p=pf(a.pid), b=p.builds.filter(function(x){return x.id===a.build_id_})[0]; if(b.resp!=='accepted'&&!(a.how_&&a.how_.length>=5)) return err('The client has not accepted it through the share link. Say how they approved it.');
   p.approved=b.id; p.status='approved'; ev(p,'approved',a.how_); return ok(true); },
 pf_publish:function(a){ var p=pf(a.pid), b=p.builds.filter(function(x){return x.id===p.approved})[0]; if(!b.check) return err('Run the checks on the approved prototype first.'); if(b.check.failed) return err('The approved prototype failed '+b.check.failed+' check(s). Fix them in a revision first.');
   p.status='live'; p.live=p.approved; ev(p,'published'); return ok('https://lytmoz.com/site/?p='+p.slug); },
 pf_set_state:function(a){ var p=pf(a.pid); p.status={pause:'paused',resume:p.mode==='connect'?'connected':'live',unpublish:'approved',archive:'archived'}[a.action_]; ev(p,{pause:'paused',resume:'resumed',unpublish:'unpublished',archive:'archived'}[a.action_],a.why_); return ok(true); },
 pf_template_build:function(a){ var p=pf(a.pid); if(!/^\s*<!doctype html/i.test(a.html_||'')) return err('The page is not complete.'); var b={id:++nb,status:'ready',provider:a.kind_,html:a.html_,parent:a.parent_||null,at:new Date().toISOString()}; p.builds.push(b); if(p.status==='planning'||p.status==='spec_ready') p.status='building'; ev(p,'build_linked'); window.__TPLSAVED=a; return ok(b.id); },
 pf_build_html:function(a){ var p=pf(a.pid), b=p.builds.filter(function(x){return x.id===a.build_id_})[0]; return b?ok(b.html||GOOD):err('That prototype is not part of this website.'); },
 pf_note:function(a){ ev(pf(a.pid),'note',a.note_); return ok(true); }
};
var ofetch=window.fetch; window.__FN=[];
window.fetch=function(u,o){
  u=String(u); var m=u.match(/\/functions\/v1\/(ai-build|platform-connect)$/); if(!m) return ofetch.apply(this,arguments);
  var body=JSON.parse(o.body); window.__FN.push([m[1],body]); var res;
  if(m[1]==='ai-build') res=window.__NOAI?[400,{error:'Claude is not connected. The owner connects it in AI & Integrations.'}]:[200,{id:++nb,status:'running'}];
  else { var p=pf(body.platform_id); if(p.id===2){ p.status='connected'; p.verified_at=new Date().toISOString(); p.tech={platform:'custom',title:'Kofi Tours'}; p.pages=['https://kofitours.com/','https://kofitours.com/trips'];
      p.check={failed:0,warned:0,at:new Date().toISOString(),results:[{check:'Site reachable',level:'ok',detail:'Answered 200 in 300 ms'},{check:'Ownership verified',level:'ok',detail:'The Lytmoz verification tag is on the home page'}]}; ev(p,'verified'); res=[200,{status:'connected',failed:0,warned:0,pages:2}]; }
    else res=[200,{status:p.status,failed:0,warned:0,pages:3}]; }
  return Promise.resolve(new Response(JSON.stringify(res[1]),{status:res[0],headers:{'Content-Type':'application/json'}}));
};
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})}; }
 else { var og=c.auth.getSession.bind(c.auth); c.auth.getSession=function(){return og().then(function(s){ if(!s.data.session) s.data.session={access_token:'x',user:{id:ME}}; return s; })}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:ME,name:names[ME],role:'staff',email:'ama@lytmoz.com'}]); if(t==='ai_builds'&&window.__WBPREVIEW) return qq([{title:'Ama Bakes',html:GOOD}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
