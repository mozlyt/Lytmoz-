// In-memory stand-in for the eCommerce database functions (mk_*, pf_* for marketplaces, market_public, mk_enquire) and
// the market-sync function, for browser checks only (rules are tested in tests/db/app23_ecommerce_test.sql).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff';
function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function now(){return new Date().toISOString()}
var P=[{id:1,kind:'marketplace',mode:'create',name:'Accra Wellness Market',slug:'accra-wellness',status:'planning',settings:{currency:'GHS',layout:'products_first',arrange:'manual',tagline:'Wellness for every home'},client:null}];
var DATA={1:{sources:[{id:10,kind:'manual',label:'Added in HQ',item_kind:'product',currency:'GHS',items:0}],categories:[],items:[],history:[{at:now(),kind:'created',detail:{},who:'Mensah Augustus'}]}};
var seq=100, SHOP_ROWS=[{ref:'11',name:'Kente dress',price:'450.00',photo:'https://picsum.photos/seed/kente/400',category:'Fashion',buy_url:'https://amafashion.com/products/kente-dress'},{ref:'12',name:'Head wrap',price:'60.00',photo:null,category:'Fashion',buy_url:'https://amafashion.com/products/head-wrap'}];
var MOZ_ROWS=[{ref:'1',name:'Full-Body Massage Chair',price:'2500.00',photo:'https://picsum.photos/seed/chair/400',category:'Massage tools',buy_url:'https://mozlyt.com/gh/shop.html'},{ref:'2',name:'Acupressure Mat',price:null,photo:'https://picsum.photos/seed/mat/400',category:'Massage tools',buy_url:'https://mozlyt.com/gh/shop.html'}];
window.__ENQ=[]; window.__SYNC=[]; window.__TAPS=[];
var SVC_ROWS=['Shiatsu massage','Chair massage'].map(function(n){return {ref:n,name:n,price:null,photo:null,category:null}});
if(window.__MKT_LIVE){P[0].status='live';P[0].settings.contact='+233 53 872 9743';var d0=DATA[1];var c1={id:50,name:'Massage tools',position:0,items:0},c2={id:51,name:'Fashion',position:1,items:0};d0.categories=[c1,c2];
 d0.items=[{id:60,source_id:10,source:'MOZLYT',source_kind:'connected',kind:'product',name:'Full-Body Massage Chair',description:'Full body <b>relief</b>',price:'2500.00',currency:'GHS',photo_url:null,buy_url:'https://mozlyt.com/gh/shop.html?p=1',category_id:50,visible:true,position:0,missing:false},
  {id:61,source_id:10,source:'MOZLYT',source_kind:'connected',kind:'product',name:'Acupressure Mat',description:null,price:null,currency:'GHS',photo_url:null,buy_url:'https://mozlyt.com/gh/shop.html',category_id:50,visible:true,position:1,missing:false},
  {id:62,source_id:11,source:'Ama Fashion',source_kind:'shop',kind:'product',name:'Kente dress',description:null,price:'450.00',currency:'GHS',photo_url:null,buy_url:'https://amafashion.com/products/kente-dress',category_id:51,visible:true,position:2,missing:false},
  {id:65,source_id:10,source:'MOZLYT services',source_kind:'connected',kind:'service',name:'Shiatsu massage',description:'60 minutes at home',price:'300.00',currency:'GHS',photo_url:null,buy_url:'https://mozlyt.com/gh/services.html',category_id:null,visible:true,position:5,missing:false},
  {id:63,source_id:10,source:'Added in HQ',source_kind:'manual',kind:'service',name:'Home massage (60 min)',description:'At your home',price:'250.00',currency:'GHS',photo_url:null,buy_url:null,category_id:null,visible:true,position:3,missing:false},
  {id:64,source_id:10,source:'Added in HQ',source_kind:'manual',kind:'product',name:'Hidden thing',description:null,price:'1.00',currency:'GHS',photo_url:null,buy_url:null,category_id:null,visible:false,position:4,missing:false}];}
function D(pid){return DATA[pid]} window.__MK={DATA:DATA,P:P};
function hqf(d,i){var s=d.sources.filter(function(x){return x.id===i.source_id})[0];if(!s||s.kind!=='connected'||!s._map)return [];return ['price','photo','description'].filter(function(f){return !s._map[f]})}
function deco(d,i){return Object.assign({},i,{hq_fields:hqf(d,i),taps_30:window.__TAPS.filter(function(t){return t.iid===i.id}).length})} function plat(pid){return P.filter(function(p){return p.id===pid})[0]}
function ev(pid,kind,detail,note){D(pid).history.unshift({at:now(),kind:kind,detail:detail||{},note:note||null,who:staff?'Efe Shop':'Mensah Augustus'})}
function cat(pid,name){if(!name)return null;var c=D(pid).categories.filter(function(x){return x.name.toLowerCase()===name.toLowerCase()})[0];if(!c){c={id:seq++,name:name,position:D(pid).categories.length,items:0};D(pid).categories.push(c)}return c.id}
function counts(pid){var d=D(pid);d.categories.forEach(function(c){c.items=d.items.filter(function(i){return i.category_id===c.id}).length});d.sources.forEach(function(s){s.items=d.items.filter(function(i){return i.source_id===s.id}).length})}
function row(p){return {id:p.id,kind:p.kind,mode:'create',name:p.name,slug:p.slug,status:p.status,client:p.client,public_url:p.status==='live'?'https://lytmoz.com/market/?m='+p.slug:null}}
var F={
 pf_who:function(){return ok({view:true,websites:!staff,marketplaces:true,generate:!staff,owner:!staff})},
 pf_list:function(a){if(a.kind_!=='marketplace')return ok([]);return ok(P.filter(function(p){return !a.q_||p.name.toLowerCase().indexOf(a.q_.toLowerCase())>=0}).map(row))},
 pf_create:function(a){var f=a.f;if(!f.name||f.name.length<2)return err('Give it a name (2 to 120 characters).');var id=seq++,sl=(f.slug||f.name).toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');P.unshift({id:id,kind:'marketplace',mode:'create',name:f.name,slug:sl,status:'planning',settings:{},client:null});DATA[id]={sources:[{id:seq++,kind:'manual',label:'Added in HQ',item_kind:'product',currency:'GHS',items:0}],categories:[],items:[],history:[{at:now(),kind:'created',detail:{},who:'Mensah Augustus'}]};return ok(id)},
 mk_get:function(a){var p=plat(a.pid),d=D(a.pid);counts(a.pid);return ok({platform:Object.assign(row(p),{settings:p.settings,link:'https://lytmoz.com/market/?m='+p.slug}),manager:true,owner:!staff,sources:d.sources,categories:d.categories.slice().sort(function(x,y){return x.position-y.position}),items:d.items.slice().sort(function(x,y){return x.position-y.position}).map(function(i){return deco(d,i)}),taps:{d7:window.__TAPS.length,d30:window.__TAPS.length},
   shops:[{id:5,name:'Ama Fashion',url:'https://amafashion.com',type:'shopify'}],businesses:staff?null:[{key:'mozlyt',name:'MOZLYT',enabled:true}],history:d.history})},
 mk_settings:function(a){var p=plat(a.pid);if(a.s.contact&&!/^[+0-9][0-9 ()./-]{5,39}$/.test(a.s.contact))return err('Give a phone or WhatsApp number, for example +233 24 000 0000.');Object.keys(a.s).forEach(function(k){if(a.s[k]==='')delete p.settings[k];else p.settings[k]=a.s[k]});ev(a.pid,'settings',{changed:Object.keys(a.s)});return ok(p.settings)},
 mk_category_save:function(a){var d=D(a.pid),n=(a.name_||'').trim();if(!n)return err('Give the category a name (up to 60 characters).');if(d.categories.some(function(c){return c.name.toLowerCase()===n.toLowerCase()&&c.id!==a.cid}))return err('There is already a category called '+n+'.');
   if(a.cid){d.categories.filter(function(c){return c.id===a.cid})[0].name=n}else{cat(a.pid,n)}ev(a.pid,'category',{name:n,action:a.cid?'renamed':'added'});return ok(1)},
 mk_category_delete:function(a){var d=D(a.pid);d.categories=d.categories.filter(function(c){return c.id!==a.cid});d.items.forEach(function(i){if(i.category_id===a.cid)i.category_id=null});return ok(true)},
 mk_categories_order:function(a){var d=D(a.pid);a.ids.forEach(function(id,n){d.categories.filter(function(c){return c.id===id})[0].position=n});return ok(true)},
 mk_item_save:function(a){var d=D(a.pid),f=a.f;if(!f.name)return err('Give it a name (up to 160 characters).');if(f.price&&!/^[0-9]{1,12}(\.[0-9]{1,2})?$/.test(f.price))return err('Write the price as a number, for example 150 or 150.50.');if(f.photo_url&&!/^https:\/\//.test(f.photo_url))return err('The photo must be an https link.');
   var man=d.sources.filter(function(s){return s.kind==='manual'})[0];
   if(a.iid){var i=d.items.filter(function(x){return x.id===a.iid})[0];Object.assign(i,{kind:f.kind,name:f.name,price:f.price?Number(f.price).toFixed(2):null,description:f.description||null,photo_url:f.photo_url||null,buy_url:f.buy_url||null,category_id:f.category_id?+f.category_id:null})}
   else d.items.push({id:seq++,source_id:man.id,source:'Added in HQ',source_kind:'manual',kind:f.kind,name:f.name,description:f.description||null,price:f.price?Number(f.price).toFixed(2):null,currency:'GHS',photo_url:f.photo_url||null,buy_url:f.buy_url||null,category_id:f.category_id?+f.category_id:null,visible:true,position:d.items.length,missing:false});
   ev(a.pid,'listing',{name:f.name,action:a.iid?'edited':'added'});return ok(1)},
 mk_item_set:function(a){var i=D(a.pid).items.filter(function(x){return x.id===a.iid})[0];if('visible' in a.f)i.visible=a.f.visible;if('category_id' in a.f)i.category_id=a.f.category_id;
   if('price' in a.f){if(a.f.price&&!/^[0-9]{1,12}(\.[0-9]{1,2})?$/.test(a.f.price))return err('Write the price as a number, for example 150 or 150.50.');i.price=a.f.price?Number(a.f.price).toFixed(2):null}
   if('photo_url' in a.f){if(a.f.photo_url&&!/^https:\/\//.test(a.f.photo_url))return err('The photo must be an https link.');i.photo_url=a.f.photo_url||null}
   if('description' in a.f)i.description=a.f.description||null;
   if('price' in a.f||'photo_url' in a.f||'description' in a.f){ev(a.pid,'listing',{name:i.name,action:Object.keys(a.f).join(', ')});return ok(i)}
   ev(a.pid,'listing',{name:i.name,action:'visible' in a.f?(i.visible?'shown':'hidden'):'category'});return ok(i)},
 mk_item_delete:function(a){var d=D(a.pid);d.items=d.items.filter(function(x){return x.id!==a.iid});return ok(true)},
 mk_items_order:function(a){var d=D(a.pid);a.ids.forEach(function(id,n){d.items.filter(function(i){return i.id===id})[0].position=n});ev(a.pid,'listings_ordered',{count:a.ids.length});return ok(true)},
 mk_source_add:function(a){var d=D(a.pid),f=a.f,s;if(f.kind==='shop'){if(d.sources.some(function(x){return x.kind==='shop'}))return err('That shop is already a source of this marketplace.');s={id:seq++,kind:'shop',label:'Ama Fashion',site:'https://amafashion.com',item_kind:f.item_kind,items:0,last_sync_at:null}}
   else{if(!/^[a-z][a-z0-9_]{2,62}$/.test(f.fn||''))return err('Give the name of the business\'s public catalogue function.');if(!f.field_map.id||!f.field_map.name)return err('The field map needs at least id and name, using field names only.');s={id:seq++,kind:'connected',label:f.label,business:f.business,fn:f.fn,item_kind:f.item_kind,items:0,last_sync_at:null,_map:f.field_map,_args:f.args,_buy:f.buy_url}}
   d.sources.unshift(s);ev(a.pid,'source_added',{label:s.label});return ok(s.id)},
 mk_source_remove:function(a){var d=D(a.pid);if(!a.why_||a.why_.length<3)return err('Give a reason (at least 3 characters).');d.sources=d.sources.filter(function(s){return s.id!==a.sid});d.items=d.items.filter(function(i){return i.source_id!==a.sid});ev(a.pid,'source_removed',{label:'source'},a.why_);return ok(true)},
 mk_set_state:function(a){var p=plat(a.pid),d=D(a.pid);if(a.action_==='publish'){if(!d.items.some(function(i){return i.visible&&!i.missing}))return err('Add or show at least one listing first.');p.status='live';ev(a.pid,'published',{});return ok('live')}
   if(!a.why_||a.why_.length<3)return err('Give a reason (3 to 500 characters).');p.status={pause:'paused',resume:'live',unpublish:'planning',archive:'archived'}[a.action_];ev(a.pid,{pause:'paused',resume:'resumed',unpublish:'unpublished',archive:'archived'}[a.action_],{},a.why_);return ok(p.status)},
 market_public:function(a){var p=P.filter(function(x){return x.slug===a.slug_&&x.status==='live'})[0];if(!p)return ok(null);var d=D(p.id),lay=p.settings.layout||'products_first';
   var items=d.items.filter(function(i){return i.visible&&!i.missing}).slice().sort(function(x,y){var k=function(i){return lay==='products_first'?(i.kind==='service'?1:0):lay==='services_first'?(i.kind==='product'?1:0):0};return k(x)-k(y)||x.position-y.position});
   return ok({name:p.name,slug:p.slug,tagline:p.settings.tagline||null,contact:p.settings.contact||null,layout:lay,categories:d.categories.filter(function(c){return items.some(function(i){return i.category_id===c.id})}).map(function(c){return {id:c.id,name:c.name}}),
     items:items.map(function(i){return {id:i.id,kind:i.kind,name:i.name,description:i.description,price:i.price,currency:i.currency,photo:i.photo_url,buy_url:i.buy_url,category_id:i.category_id}})})},
 mk_buy_tap:function(a){window.__TAPS.push(a);return ok(true)},
 mk_enquire:function(a){if(!/^[+0-9][0-9 ()./-]{5,39}$/.test(a.whatsapp_||''))return err('Give a phone or WhatsApp number we can reach you on.');if(!a.message_||a.message_.length<2)return err('Write your question (up to 2,000 characters).');window.__ENQ.push(a);return ok(true)}
};
var ofetch=window.fetch;
window.fetch=function(u,o){
  if(String(u).indexOf('/functions/v1/market-sync')<0) return ofetch.apply(this,arguments);
  var b=JSON.parse(o.body); window.__SYNC.push(b); var pid=P.filter(function(p){return D(p.id).sources.some(function(s){return s.id===b.source})})[0].id, d=D(pid), s=d.sources.filter(function(x){return x.id===b.source})[0];
  var rows=s.kind==='shop'?SHOP_ROWS:(s.fn==='provider_service_list'?SVC_ROWS:MOZ_ROWS), added=0;
  rows=rows.map(function(r){return s._buy?Object.assign({},r,{buy_url:s._buy.split('{id}').join(encodeURIComponent(r.ref))}):r});
  rows.forEach(function(r){var i=d.items.filter(function(x){return x.source_id===s.id&&x._ref===r.ref})[0];if(!i){d.items.push({id:seq++,_ref:r.ref,source_id:s.id,source:s.label,source_kind:s.kind,kind:s.item_kind,name:r.name,description:null,price:r.price,currency:'GHS',photo_url:r.photo,buy_url:r.buy_url,category_id:cat(pid,r.category),visible:true,position:d.items.length,missing:false});added++}});
  s.last_sync_at=now();s.last_sync_ok=true;D(pid).history.unshift({at:now(),kind:'synced',detail:{source:s.label,ok:true,seen:rows.length,added:added,gone:0,by:staff?'Efe Shop':'Mensah Augustus'},who:null});
  return Promise.resolve(new Response(JSON.stringify({ok:true,seen:rows.length,added:added,gone:0}),{status:200,headers:{'Content-Type':'application/json'}}));
};
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'efe@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Efe Shop',role:'staff',email:'efe@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
