// App 76 — Backup & Recovery (owner only): make a backup of the company's records, download it to the phone,
// and restore missing rows of one table at a time. A restore never runs without the owner typing the
// confirmation on screen, and it only adds back rows that are missing; it never changes or deletes existing rows.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Backup & Recovery', 'db');
 var S={data:null,error:null,restore:null,preview:null};
 var EV={created:'Backup made',downloaded:'Downloaded',removed:'Stored copy removed',restore_previewed:'Restore previewed',restored:'Restored',restore_failed:'Restore refused by the database'};
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'Backup & Recovery needs its database update before it can be used.';if(/42501|permission/i.test(m)&&!/[.!?]$/.test(m))return 'Backup & Recovery is for the owner.';return m;}
 function root(){return document.getElementById('bk-root');}
 function load(){return rpc('bk_context').then(function(d){S.data=d;S.error=null;},function(e){S.error=friendly(e);});}
 function open(){S.restore=null;S.preview=null;var r=root();if(r)r.innerHTML='<p class="muted">Loading backups…</p>';load().then(paint);}
 function size(b){b=Number(b)||0;return b<1024?b+' bytes':b<1048576?(b/1024).toFixed(1)+' KB':(b/1048576).toFixed(1)+' MB';}
 function when(t){return t?new Date(t).toLocaleString():'';}
 // File name for a downloaded backup, from its creation time (UTC): lytmoz-backup-20261222-0415.json
 function fileName(created){var d=new Date(created),p=function(n){return ('0'+n).slice(-2);};return 'lytmoz-backup-'+d.getUTCFullYear()+p(d.getUTCMonth()+1)+p(d.getUTCDate())+'-'+p(d.getUTCHours())+p(d.getUTCMinutes())+'.json';}
 function bk(id){return (S.data.backups||[]).filter(function(b){return b.id===id;})[0];}
 function stored(){return (S.data.backups||[]).filter(function(b){return b.stored;}).length;}
 function top(){var n=stored(),max=S.data.max_stored||5;return '<div class="card stack"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>Make a backup</strong><span class="pill">'+n+' of '+max+' stored</span></div><p class="muted" style="margin:0">A backup copies every table of HQ\'s database. Secret keys and sign-in tokens are left out. Files kept in Documents and Sign, and people\'s sign-in accounts, are not included.</p>'+(n>=max?'<p class="msg err" style="margin:0">Five backups are stored. Download the oldest and remove its stored copy to make room.</p>':'<button class="btn" data-bk-make>Make a backup now</button>')+'</div>';}
 function card(b){var rows=(b.tables||[]).filter(function(t){return t.rows>0;}).length;
  return '<article class="card stack" style="gap:6px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+esc(when(b.created_at))+'</strong><span class="pill">'+(b.stored?'Stored':'Removed')+'</span></div><div class="muted">'+esc([b.by?'by '+b.by:'',Number(b.row_total).toLocaleString()+' records',rows+' tables with data',size(b.size_bytes),b.downloads?'downloaded '+b.downloads+'×':'not downloaded yet'].filter(Boolean).join(' · '))+'</div>'+(b.note?'<div class="muted">'+esc(b.note)+'</div>':'')+'<div class="muted" style="font-size:12px;word-break:break-all">Check code '+esc(String(b.checksum).slice(0,16))+'…</div>'+
   (b.stored?'<div class="row" style="gap:6px;flex-wrap:wrap"><button class="btn small" data-bk-download="'+b.id+'">Download</button><button class="btn small ghost" data-bk-restore="'+b.id+'">Restore from this</button><button class="btn small ghost" data-bk-remove="'+b.id+'">Remove stored copy</button></div>':'<div class="muted">Removed '+esc(when(b.removed_at))+'</div>')+'</article>';}
 function restoreView(){var b=bk(S.restore);if(!b)return '';var ok=(b.tables||[]).filter(function(t){return t.restorable&&t.rows>0;}),no=(b.tables||[]).filter(function(t){return !t.restorable&&t.rows>0;});
  var pv=S.preview;
  return '<button class="btn small ghost" data-bk-back>Back to backups</button><div class="card stack"><strong>Restore from the backup of '+esc(when(b.created_at))+'</strong><p class="muted" style="margin:0">Choose one table. You see what would come back first. A restore only adds back records that are missing now; it never changes or deletes a record that exists.</p>'+
   (ok.length?'<form id="bk-pick" class="row" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><label style="flex:1;min-width:180px">Table<select name="table">'+ok.map(function(t){return '<option value="'+esc(t.name)+'"'+(pv&&pv.table===t.name?' selected':'')+'>'+esc(t.name)+' ('+t.rows+')</option>';}).join('')+'</select></label><button class="btn small ghost">Check what would come back</button></form>':'<p class="muted">No table in this backup can be restored.</p>')+
   (pv?'<div class="card stack" style="gap:6px"><strong>'+esc(pv.table)+'</strong><div class="muted">'+pv.in_backup+' in the backup · '+pv.still_here+' still here · '+pv.missing+' missing</div>'+(pv.missing>0?'<button class="btn danger" data-bk-do>Restore '+pv.missing+' missing record'+(pv.missing===1?'':'s')+'</button>':'<p class="muted" style="margin:0">Nothing is missing, so there is nothing to restore.</p>')+'</div>':'')+
   (no.length?'<details><summary class="muted" style="cursor:pointer">Tables that are never restored ('+no.length+')</summary><p class="muted">These control access, governance or owner settings, are logs, or had secret columns left out. Restoring them could bring back old access, so they stay out of restores: '+esc(no.map(function(t){return t.name;}).join(', '))+'.</p></details>':'')+'</div>';}
 function history(){var h=S.data.history||[];if(!h.length)return '';return '<div class="card stack"><strong>History</strong>'+h.slice(0,20).map(function(e){return '<div class="muted">'+esc(when(e.at))+' · '+esc(EV[e.event]||e.event)+(e.detail&&e.detail.table?' · '+esc(e.detail.table):'')+(e.detail&&e.detail.added!=null?' · '+e.detail.added+' added':'')+(e.by?' · '+esc(e.by):'')+'</div>';}).join('')+'</div>';}
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML='<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-bk-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  var list=S.data.backups||[];
  r.innerHTML=S.restore?restoreView():top()+'<div class="stack">'+(list.length?list.map(card).join(''):'<div class="card"><p class="muted" style="margin:0">No backups yet.</p></div>')+'</div>'+history()+'<div class="card"><strong>Keep a copy off HQ</strong><p class="muted" style="margin:0">Stored backups live in the same database as HQ. Download each backup and keep the file somewhere safe, such as your Google Drive.</p></div>';}
 function save(d){var blob=new Blob([JSON.stringify({checksum:d.checksum,backup:d.backup})],{type:'application/json'}),url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download=fileName(d.created_at);document.body.appendChild(a);a.click();setTimeout(function(){URL.revokeObjectURL(url);a.remove();},1000);}
 document.addEventListener('click',function(e){var b;
  if(e.target.closest('[data-bk-retry]')){open();return;}
  if(e.target.closest('[data-bk-back]')){S.restore=null;S.preview=null;load().then(paint);return;}
  if(e.target.closest('[data-bk-make]')){UI.ask({title:'Make a backup now?',fields:[{name:'note',label:'Note',maxlength:200,placeholder:'Before the price change'}],action:'Make backup',run:function(v){return rpc('bk_create',{note_:v.note||''});},done:'Backup made.'}).then(function(v){if(v)return load().then(paint);});return;}
  if((b=e.target.closest('[data-bk-download]'))){var id=Number(b.dataset.bkDownload);b.disabled=true;rpc('bk_download',{id_:id}).then(function(d){save(d);UI.ok('Backup file downloaded.');return load().then(paint);}).catch(function(x){b.disabled=false;UI.fail(friendly(x));});return;}
  if((b=e.target.closest('[data-bk-remove]'))){var rid=Number(b.dataset.bkRemove),x=bk(rid);
   UI.confirm({title:'Remove the stored copy of this backup?',points:['Download it first if you want to keep it.','The record that a backup was made stays in the history.'],action:'Remove stored copy',danger:true,irreversible:true,typeToConfirm:'REMOVE',
    run:function(){return rpc('bk_remove',{id_:rid,confirm_:'REMOVE'});},done:'Stored copy removed.'}).then(function(ok){if(ok)return load().then(paint);});return;}
  if((b=e.target.closest('[data-bk-restore]'))){S.restore=Number(b.dataset.bkRestore);S.preview=null;paint();return;}
  if(e.target.closest('[data-bk-do]')){var pv=S.preview;if(!pv)return;
   UI.confirm({title:'Restore '+pv.missing+' missing record'+(pv.missing===1?'':'s')+' to '+pv.table+'?',points:['Only records that are missing now are added back, with their old details.','No existing record is changed or deleted.','Added records stay; remove them in their app if you change your mind.'],action:'Restore',danger:true,typeToConfirm:pv.confirm_text,
    run:function(){return rpc('bk_restore',{id_:S.restore,table_:pv.table,confirm_:pv.confirm_text}).then(function(r){if(r&&r.ok===false)throw new Error(r.error);return r;});},done:function(r){return (r&&r.added||0)+' record(s) restored.';}})
   .then(function(ok){if(ok){S.preview=null;return load().then(paint);}});}});
 document.addEventListener('submit',function(e){var f=e.target;if(f.id!=='bk-pick')return;e.preventDefault();var t=new FormData(f).get('table');
  rpc('bk_restore_preview',{id_:S.restore,table_:t}).then(function(p){S.preview=p;paint();}).catch(function(x){UI.fail(friendly(x));});});
 window.LZBackup={open:open,fileName:fileName};
})();
