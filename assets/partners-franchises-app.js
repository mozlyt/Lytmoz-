// App 79 — Partners & Franchises: owner-managed network register and commission evidence.
(function () {
 'use strict';
 if(!window.LZOwner||!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Partners & Franchises', 'biz');
 var S={data:null,error:'',kind:'all',editing:null,tab:'partners',busy:false};
 var $=function(id){return document.getElementById(id);};
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function load(){S.error='';return rpc('partners_context').then(function(d){S.data=d;}).catch(function(e){S.error=/schema cache|PGRST202|Could not find/i.test(e.message||'')?'Partners & Franchises needs its database migration before use.':(e.message||'Unable to load partner records.');S.data=null;});}
 function list(){return S.data&&S.data.partners||[];}
 function money(v,c){return esc((c||'GHS')+' '+Number(v||0).toLocaleString(undefined,{minimumFractionDigits:2,maximumFractionDigits:2}));}
 function badge(v){return '<span class="pill">'+esc(String(v||'').replace(/_/g,' '))+'</span>';}
 function options(items,value){return items.map(function(x){return '<option value="'+esc(x[0])+'"'+(String(value)===String(x[0])?' selected':'')+'>'+esc(x[1])+'</option>';}).join('');}
 function partnerForm(p){
  p=p||{};
  var parents=list().filter(function(x){return x.id!==p.id&&x.status!=='closed';});
  return '<form id="partner-form" class="card stack" style="gap:10px"><div class="row between"><strong>'+(p.id?'Edit partner':'Register a partner')+'</strong><button type="button" class="btn small ghost" data-p-cancel>Close</button></div>'+
   '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:9px"><label>Partner code<input name="partner_code" required maxlength="32" value="'+esc(p.partner_code||'')+'" placeholder="e.g. ACC-001"></label><label>Partner / franchise name<input name="name" required maxlength="160" value="'+esc(p.name||'')+'"></label>'+
   '<label>Network role<select name="kind">'+options([['franchise','Franchise'],['distributor','Distributor'],['reseller','Reseller'],['marketer','Marketer'],['affiliate','Affiliate']],p.kind||'franchise')+'</select></label>'+
   '<label>Parent partner<select name="parent_partner_id">'+options([['','No parent / top level']].concat(parents.map(function(x){return [x.id,x.partner_code+' · '+x.name];})),p.parent_partner_id||'')+'</select></label>'+
   '<label>Contact person<input name="contact_name" maxlength="140" value="'+esc(p.contact_name||'')+'"></label><label>Email<input name="email" type="email" maxlength="254" value="'+esc(p.email||'')+'"></label>'+
   '<label>Phone<input name="phone" maxlength="40" value="'+esc(p.phone||'')+'"></label><label>Territory / branch<input name="territory" maxlength="160" value="'+esc(p.territory||'')+'" placeholder="Region, city or market"></label>'+
   '<label>Agreement<select name="agreement_status">'+options([['pending','Pending'],['active','Active'],['expired','Expired'],['terminated','Terminated']],p.agreement_status||'pending')+'</select></label>'+
   '<label>Relationship status<select name="status">'+options([['prospect','Prospect'],['active','Active'],['paused','Paused'],['closed','Closed']],p.status||'prospect')+'</select></label>'+
   '<label>Commission rate (%)<input name="commission_rate" type="number" min="0" max="100" step="0.001" required value="'+esc(p.commission_rate==null?'0':p.commission_rate)+'"></label>'+
   '<label>Start date<input name="start_date" type="date" value="'+esc(p.start_date||'')+'"></label><label>End date<input name="end_date" type="date" value="'+esc(p.end_date||'')+'"></label></div>'+
   '<label>Internal notes<textarea name="notes" rows="2" maxlength="2000">'+esc(p.notes||'')+'</textarea></label><p class="msg" role="status" hidden></p><button class="btn" '+(S.busy?'disabled':'')+'>Save partner record</button></form>';
 }
 function commissionForm(){
  var active=list().filter(function(p){return p.status==='active';});
  if(!S.data.can_commission)return '';
  return '<form id="partner-commission" class="card stack" style="gap:9px"><strong>Record a commission entry</strong><p class="muted" style="margin:0">Records an internal commission liability or adjustment. This does not transfer money.</p>'+
   '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:8px"><label>Active partner<select name="partner_id" required>'+options([['','Choose partner']].concat(active.map(function(p){return [p.id,p.partner_code+' · '+p.name];})),'')+'</select></label>'+
   '<label>Reference<input name="reference" required maxlength="160" placeholder="Sale or period reference"></label><label>Amount<input name="amount" type="number" min="0.01" step="0.01" required></label><label>Currency<select name="currency">'+options([['GHS','GHS'],['NGN','NGN'],['USD','USD'],['GBP','GBP'],['EUR','EUR']],'GHS')+'</select></label>'+
   '<label>Entry type<select name="entry_type">'+options([['earned','Earned'],['adjustment','Adjustment'],['reversal','Reversal']],'earned')+'</select></label><label>Review state<select name="state">'+options([['pending','Pending'],['approved','Approved'],['paid','Marked paid (manual record)'],['void','Void']],'pending')+'</select></label>'+
   '<label>Period from<input name="period_start" type="date"></label><label>Period to<input name="period_end" type="date"></label></div><label>Description<input name="description" maxlength="500"></label><p class="msg" role="status" hidden></p><button class="btn">Save commission entry</button></form>';
 }
 function render(){
  if(S.error)return '<div class="stack"><h2>Partners & Franchises</h2><p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-p-retry>Retry</button></div>';
  if(!S.data)return '<p class="muted">Loading partner network…</p>';
  var d=S.data,rows=list().filter(function(p){return S.kind==='all'||p.kind===S.kind;});
  var stats=d.stats||{};
  var tabs='<div class="row" style="gap:7px;flex-wrap:wrap"><button class="btn small '+(S.tab==='partners'?'':'ghost')+'" data-p-tab="partners">Partner register</button>'+(d.can_commission?'<button class="btn small '+(S.tab==='commissions'?'':'ghost')+'" data-p-tab="commissions">Commission ledger</button>':'')+'</div>';
  var head='<div><div class="row between" style="gap:8px;flex-wrap:wrap"><div><h2 style="margin:0">Partners & Franchises</h2><p class="muted" style="margin:4px 0 0">Manage franchises, distributors, resellers, marketers and affiliates from one HQ.</p></div>'+(d.can_manage?'<button class="btn" data-p-new>+ Add partner</button>':'')+'</div></div>'+
   '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(125px,1fr));gap:8px"><div class="card"><small class="muted">Network partners</small><h3>'+stats.partners+'</h3></div><div class="card"><small class="muted">Active</small><h3>'+stats.active+'</h3></div><div class="card"><small class="muted">Agreements pending</small><h3>'+stats.pending_agreements+'</h3></div><div class="card"><small class="muted">Commissions pending</small><h3>'+stats.commission_pending+'</h3></div></div>'+tabs;
  if(S.tab==='commissions'){
   var cs=d.commissions||[];
   return '<div class="stack" style="gap:12px">'+head+commissionForm()+'<div class="card stack"><strong>Commission history</strong><div class="table"><table><thead><tr><th>Partner</th><th>Reference</th><th>Amount</th><th>Type / state</th><th>Date</th></tr></thead><tbody>'+(cs.map(function(c){return '<tr><td>'+esc(c.partner_name)+'</td><td>'+esc(c.reference)+'<small class="muted">'+esc(c.description||'')+'</small></td><td>'+money(c.amount,c.currency)+'</td><td>'+badge(c.entry_type)+' '+badge(c.state)+'</td><td>'+esc(new Date(c.created_at).toLocaleDateString())+'</td></tr>';}).join('')||'<tr><td colspan="5" class="muted">No commission entries yet.</td></tr>')+'</tbody></table></div></div><p class="muted" style="font-size:12px">Commission entries are append-only. Corrections require a new adjustment or reversal; no payment gateway or bank transfer is connected.</p></div>';
  }
  var filter='<div class="row" style="gap:8px;flex-wrap:wrap">'+
   '<select id="partner-kind">'+options([['all','All partner types'],['franchise','Franchises'],['distributor','Distributors'],['reseller','Resellers'],['marketer','Marketers'],['affiliate','Affiliates']],S.kind)+'</select><small class="muted">'+rows.length+' records</small></div>';
  var table='<div class="table"><table><thead><tr><th>Partner</th><th>Type / parent</th><th>Territory</th><th>Agreement</th><th>Status</th><th>Commission</th>'+(d.can_manage?'<th></th>':'')+'</tr></thead><tbody>'+
   (rows.map(function(p){return '<tr><td><strong>'+esc(p.name)+'</strong><small class="muted">'+esc(p.partner_code)+' · '+esc(p.contact_name||'No contact')+'</small><small class="muted">'+esc(p.email||p.phone||'')+'</small></td><td>'+badge(p.kind)+(p.parent_name?'<small class="muted">Under '+esc(p.parent_name)+'</small>':'<small class="muted">Top level</small>')+'</td><td>'+esc(p.territory||'—')+'</td><td>'+badge(p.agreement_status)+'</td><td>'+badge(p.status)+'</td><td>'+esc(String(p.commission_rate))+'%<small class="muted">Recorded: '+Object.keys(p.commission_totals||{}).map(function(k){return money(p.commission_totals[k],k);}).join(' · ')||'No entries'+'</small></td>'+(d.can_manage?'<td><button class="btn small ghost" data-p-edit="'+p.id+'">Edit</button></td>':'')+'</tr>';}).join('')||'<tr><td colspan="7" class="muted">No partner records match this filter.</td></tr>')+'</tbody></table></div>';
  return '<div class="stack" style="gap:12px">'+head+(S.editing!==null?partnerForm(S.editing||{}):'')+filter+table+'<p class="muted" style="font-size:12px">This is an internal partner register. It does not provision storefronts, invite external partner accounts, collect subscriptions, calculate commissions from sales automatically or execute payouts. Those integrations require separate approved workflows.</p></div>';
 }
 function repaint(){LZOwner.repaint();}
 function submitPartner(f){
  var v=Object.fromEntries(new FormData(f));var args={partner_id_:S.editing&&S.editing.id||null,partner_code_:v.partner_code,name_:v.name,kind_:v.kind,parent_partner_id_:v.parent_partner_id?Number(v.parent_partner_id):null,contact_name_:v.contact_name,email_:v.email,phone_:v.phone,territory_:v.territory,agreement_status_:v.agreement_status,status_:v.status,commission_rate_:Number(v.commission_rate),start_date_:v.start_date||null,end_date_:v.end_date||null,notes_:v.notes};
  return rpc('partners_save',args).then(function(){S.editing=null;return load();}).then(repaint);
 }
 function submitCommission(f){
  var v=Object.fromEntries(new FormData(f));
  return rpc('partners_commission_add',{partner_id_:Number(v.partner_id),reference_:v.reference,description_:v.description,amount_:Number(v.amount),currency_:v.currency,entry_type_:v.entry_type,state_:v.state,period_start_:v.period_start||null,period_end_:v.period_end||null}).then(load).then(repaint);
 }
 document.addEventListener('change',function(e){if(e.target.id==='partner-kind'){S.kind=e.target.value;repaint();}});
 document.addEventListener('click',function(e){var t=e.target.closest('[data-p-new]');if(t){S.editing={};repaint();return;}t=e.target.closest('[data-p-cancel]');if(t){S.editing=null;repaint();return;}t=e.target.closest('[data-p-edit]');if(t){S.editing=list().filter(function(p){return p.id===Number(t.dataset.pEdit);})[0]||null;repaint();return;}t=e.target.closest('[data-p-tab]');if(t){S.tab=t.dataset.pTab;repaint();return;}if(e.target.closest('[data-p-retry]'))load().then(repaint);});
 document.addEventListener('submit',function(e){var f=e.target;if(f.id!=='partner-form'&&f.id!=='partner-commission')return;e.preventDefault();if(S.busy)return;S.busy=true;var p=f.id==='partner-form'?submitPartner(f):submitCommission(f);p.catch(function(err){var m=f.querySelector('.msg');if(m)LZ.setMsg(m,err.message||'Could not save this record.','err');else UI.notify(err.message||'Could not save.','error');}).finally(function(){S.busy=false;});});
 LZOwner.addPage('partners','biz','Partners & Franchises',{load:load,render:render});
})();