// In-memory stand-in for a signed-in client of the portal, for browser checks of its dialogs only.
// Records writes in window.__W. window.__FIRE_AUTH(ev) replays an auth event (e.g. PASSWORD_RECOVERY).
(function(){
var me={id:'c1',name:'Abena Client',email:'abena@example.com',role:'client'};
var T={profiles:[me],projects:[{id:7,name:'Ama Bakery website',client_id:'c1',stage:2}],client_files:[{id:31,name:'contract.pdf',path:'c1/contract.pdf',client_id:'c1',created_at:new Date().toISOString()}],
 invoices:[],payments:[],messages:[],service_requests:[],client_sites:[],subscriptions:[]};
window.__W=[]; var authCb=[];
function q(table,data){var p=new Proxy(function(){},{get:function(t,k){
  if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null,count:Array.isArray(data)?data.length:0}).then(a,b)};
  if(k==='single'||k==='maybeSingle')return function(){return q(table,Array.isArray(data)?(data[0]||null):data)};
  if(['update','delete','insert','upsert'].indexOf(k)>=0)return function(v){__W.push([table,k,JSON.stringify(v===undefined?null:v)]);return p};
  return function(){return p}},apply:function(){return p}});return p}
var chan={on:function(){return chan},subscribe:function(){return chan},unsubscribe:function(){}};
window.supabase={createClient:function(){return{
  auth:{getSession:function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'c1'}}}})},getUser:function(){return Promise.resolve({data:{user:{id:'c1',email:me.email}}})},
    onAuthStateChange:function(cb){authCb.push(cb);return{data:{subscription:{unsubscribe:function(){}}}}},
    signOut:function(o){__W.push(['auth','signOut',JSON.stringify(o||null)]);try{sessionStorage.setItem('__signout',JSON.stringify(o||null))}catch(e){}return Promise.resolve({error:null})},
    updateUser:function(v){__W.push(['auth','updateUser',JSON.stringify(Object.keys(v))]);return Promise.resolve({data:{user:{id:'c1'}},error:null})},
    mfa:{listFactors:function(){return Promise.resolve({data:{all:[],totp:[]}})},getAuthenticatorAssuranceLevel:function(){return Promise.resolve({data:{currentLevel:'aal1',nextLevel:'aal1'}})}}},
  from:function(t){return q(t,T[t]||[])},
  rpc:function(n,a){__W.push(['rpc',n,JSON.stringify(a||null)]);return q('rpc',n==='group_people'?[{id:'c1',name:'Abena Client'}]:[])},
  storage:{from:function(){return{remove:function(x){__W.push(['storage','remove',JSON.stringify(x)]);return Promise.resolve({data:x,error:null})},createSignedUrl:function(){return Promise.resolve({data:null,error:{message:'Failed to fetch'}})},upload:function(){return Promise.resolve({data:{},error:null})}}}},
  channel:function(){return chan},removeChannel:function(){},functions:{invoke:function(){return Promise.resolve({data:{},error:null})}}
}}};
window.__FIRE_AUTH=function(ev){authCb.forEach(function(cb){cb(ev,{user:{id:'c1'}})})};
})();
