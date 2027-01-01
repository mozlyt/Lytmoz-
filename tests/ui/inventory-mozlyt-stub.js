// Adds to the stock stand-in (stock-money-stub.js) MOZLYT head-office products as inv_sync_products leaves them (one
// low on stock, one MOZLYT no longer sells) and one confirmed franchise stock order taken out by inv_stock_out
// (1 Jan 2027). Test copy only.
(function(){
var orig=window.supabase.createClient;
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc;
 c.rpc=function(n,a){
   var r=orpc(n,a);
   if(n!=='sm_context') return r;
   return Promise.resolve(r).then(function(x){ var d=JSON.parse(JSON.stringify(x.data||{}));
     d.products=(d.products||[]).concat([{id:99,code:'MOZ-93',name:'Percussion Mini Massage Gun',linked:'MOZLYT',price:120,cost:0,mine:0,store:2,total:2,with_sellers:0,active:true,tracked:true,low_stock:5},
       {id:98,code:'MOZ-7',name:'Handheld Massage Gun (Pink or Cream)',linked:'MOZLYT',price:150,cost:0,mine:0,store:0,total:0,with_sellers:0,active:true,tracked:false,low_stock:5},
       {id:97,code:'MOZ-94',name:'Old Massage Gun',linked:'MOZLYT',price:100,cost:0,mine:0,store:0,total:0,with_sellers:0,active:false,tracked:false,low_stock:5}]);
     d.moves=[{at:'2027-01-01T15:10:00+00:00',by:'Owner',id:90,day:'2027-01-01',qty:-1,kind:'adjust',source:'franchise',note:'Stock order FPO-21 to MOZLYT Kumasi',seller:null,unit_cost:null,product_id:99,seller_name:null}].concat(d.moves||[]);
     return {data:d,error:null}; }); };
 return c;
};
})();
