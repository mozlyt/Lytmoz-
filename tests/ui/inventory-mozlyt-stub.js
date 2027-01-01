// Adds to the stock stand-in (stock-money-stub.js) one product linked to MOZLYT, with low stock, and one MOZLYT
// order that took stock out, as inv_product_link and inv_from_orders leave them (1 Jan 2027). Test copy only.
(function(){
var orig=window.supabase.createClient;
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc;
 c.rpc=function(n,a){
   var r=orpc(n,a);
   if(n!=='sm_context') return r;
   return Promise.resolve(r).then(function(x){ var d=JSON.parse(JSON.stringify(x.data||{}));
     d.products=(d.products||[]).concat([{id:99,code:'MOZ-93',name:'Percussion Mini Massage Gun',linked:'MOZLYT',price:300,cost:120,mine:0,store:2,total:2,with_sellers:0,active:true,tracked:true,low_stock:5}]);
     d.moves=[{at:'2026-12-31T15:10:00+00:00',by:'MOZLYT',id:90,day:'2026-12-31',qty:-1,kind:'adjust',source:'order',note:'MOZLYT order #412 delivered',seller:null,unit_cost:null,product_id:99,seller_name:null}].concat(d.moves||[]);
     return {data:d,error:null}; }); };
 return c;
};
})();
