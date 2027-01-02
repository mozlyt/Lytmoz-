// The owner switched off Kitchen Display (33), Manufacturing (27), Shop Floor (28) and PLM (64), as the 1 Jan 2027
// migration leaves gov_applications. Wraps whatever stand-in came before it. Test copy only.
(function(){
var orig=window.supabase.createClient;
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), ofrom=c.from.bind(c);
 c.from=function(t){
   if(t!=='gov_applications') return ofrom(t);
   var rows=(window.__APPS_OFF||[27,28,33,64]).map(function(n){return {app_no:n};});
   var q={select:function(){return q;},eq:function(){return q;},order:function(){return q;},then:function(res,rej){return Promise.resolve({data:rows,error:null}).then(res,rej);}};
   return q; };
 return c;
};
})();
