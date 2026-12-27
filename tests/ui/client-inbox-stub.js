(function(){
function ago(h){return new Date(Date.now()-h*3600000).toISOString()}
var me={id:'c1',name:'Kwame Asante',email:'kwame@example.com',role:'client',chat_visible:false};
var T={profiles:[me],projects:[],client_files:[],invoices:[],payments:[],service_requests:[],client_sites:[],subscriptions:[],project_updates:[],
 messages:[{id:1,client_id:'c1',text:'Hi, my shop page is not loading on my phone.',from_admin:false,created_at:ago(30)},{id:2,client_id:'c1',text:'Thanks for telling us. We have fixed it, please check again.',from_admin:true,created_at:ago(28)}]};
var MAIL={address:'kwame@example.com',to:'support@lytmoz.com',to_name:'Lytmoz support team',convs:[
 {id:11,subject:'New logo for the website',status:'waiting',last_at:ago(2),last_dir:'out','with':'Lytmoz support team',mails:[
  {id:1,dir:'in',text:'Hello, I have a new logo. Can you put it on my website?',at:ago(26),via:'hq'},
  {id:2,dir:'out',text:'Yes, send it as a PNG and we will update the site the same day.\n\nAma, Lytmoz',at:ago(20),via:'email'},
  {id:3,dir:'in',text:'Here it is. Thank you!',at:ago(6),via:'email'},
  {id:4,dir:'out',text:'Done. The new logo is live on your website now.',at:ago(2),via:'email'}]},
 {id:12,subject:'Invoice for December',status:'done',last_at:ago(72),last_dir:'out','with':'Lytmoz support team',mails:[
  {id:5,dir:'in',text:'Please send me the December invoice.',at:ago(80),via:'hq'},{id:6,dir:'out',text:'It is in Billing now.',at:ago(72),via:'email'}]}]};
var RPC={chat_list:[{id:1,name:'Ama Mensah',business:'Account manager',last_text:'Your new logo is up',last_at:ago(1),unread:1,online:true},{id:2,name:'Lytmoz',business:'Owner',last_text:'Welcome to Lytmoz',last_at:ago(50),unread:0}],
 chat_people:[{id:'s1',name:'Ama Mensah',business:'Account manager',lytmoz:true,online:true},{id:'s2',name:'Kofi Boateng',business:'Project manager',lytmoz:true}],
 client_mail_list:MAIL,client_mail_send:{id:99,conv_id:13,to:'support@lytmoz.com'},my_contacts:[]};
window.__W=[];
function q(table,data){var p=new Proxy(function(){},{get:function(t,k){
  if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null,count:Array.isArray(data)?data.length:0}).then(a,b)};
  if(k==='single'||k==='maybeSingle')return function(){return q(table,Array.isArray(data)?(data[0]||null):data)};
  if(['update','delete','insert','upsert'].indexOf(k)>=0)return function(v){__W.push([table,k,JSON.stringify(v===undefined?null:v)]);return p};
  return function(){return p}},apply:function(){return p}});return p}
var chan={on:function(){return chan},subscribe:function(){return chan},unsubscribe:function(){}};
window.supabase={createClient:function(){return{
  auth:{getSession:function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'c1',email:me.email}}}})},getUser:function(){return Promise.resolve({data:{user:{id:'c1',email:me.email}}})},
    onAuthStateChange:function(cb){return{data:{subscription:{unsubscribe:function(){}}}}},signOut:function(){return Promise.resolve({error:null})},
    mfa:{listFactors:function(){return Promise.resolve({data:{all:[],totp:[]}})},getAuthenticatorAssuranceLevel:function(){return Promise.resolve({data:{currentLevel:'aal1',nextLevel:'aal1'}})}}},
  from:function(t){return q(t,JSON.parse(JSON.stringify(T[t]||[])))},
  rpc:function(n,a){__W.push(['rpc',n,JSON.stringify(a||null)]);return q('rpc',RPC[n]!==undefined?JSON.parse(JSON.stringify(RPC[n])):[])},
  storage:{from:function(){return{createSignedUrl:function(){return Promise.resolve({data:null,error:{message:'x'}})},upload:function(){return Promise.resolve({data:{},error:null})}}}},
  channel:function(){return chan},removeChannel:function(){},functions:{invoke:function(){return Promise.resolve({data:{},error:null})}}
}}};
})();
