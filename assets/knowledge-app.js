// App 44 — Knowledge: the staff knowledge base. Articles with a category and tags, from draft to published (and archived).
// Every active staff member reads published articles and can search them; writers (kb.write) write and publish their own;
// managers (kb.manage) add categories, pin, and edit or archive any article. "How HQ works" stays one tap away.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Knowledge', 'book');
 var S={data:null,error:null,cat:'all',view:'list',art:null,edit:null,q:'',hits:null,busy:false};
 var ST={draft:'Draft',published:'Published',archived:'Archived'};
 var EV={created:'Created',edited:'Edited',published:'Published',unpublished:'Unpublished',archived:'Archived',restored:'Restored to draft',pinned:'Pinned',unpinned:'Unpinned'};
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'Knowledge needs its database update before it can be used.';if(/42501|permission/i.test(m)&&!/[.!?]$/.test(m))return 'Your account does not have permission to do that in Knowledge.';return m;}
 function root(){return document.getElementById('kb-root');}
 function load(){return rpc('kb_context').then(function(d){S.data=d;S.error=null;},function(e){S.error=friendly(e);});}
 function open(){S.view='list';S.art=null;S.edit=null;S.hits=null;S.q='';var r=root();if(r)r.innerHTML='<p class="muted">Loading Knowledge…</p>';load().then(paint);}
 function when(t){return t?new Date(t).toLocaleDateString():'';}
 function cat(id){var c=(S.data.categories||[]).filter(function(x){return x.id===id;})[0];return c?c.name:'';}
 function paras(t){return String(t||'').split(/\n{2,}/).map(function(p){return '<p style="margin:0 0 10px;white-space:pre-wrap">'+esc(p)+'</p>';}).join('');}
 function tagsOf(t){return (t||[]).map(function(x){return '<span class="pill">'+esc(x)+'</span>';}).join(' ');}
 function card(a){return '<button type="button" class="card stack" data-kb-open="'+a.id+'" style="text-align:left;gap:4px;width:100%"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+esc(a.title)+'</strong><span>'+(a.pinned?'<span class="pill">Pinned</span> ':'')+(a.status!=='published'?'<span class="pill">'+esc(ST[a.status]||a.status)+'</span>':'')+'</span></div><span class="muted">'+esc([cat(a.category_id),a.author_name,'updated '+when(a.updated_at)].filter(Boolean).join(' · '))+'</span>'+(a.excerpt?'<span class="muted">'+esc(a.excerpt)+'</span>':'')+(a.tags&&a.tags.length?'<span>'+tagsOf(a.tags)+'</span>':'')+'</button>';}
 function list(){
  var d=S.data,arts=d.articles||[];
  var search='<form id="kb-search" class="card row" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><label style="flex:1;min-width:180px"><span class="sr">Search Knowledge</span><input type="search" name="q" minlength="2" maxlength="100" placeholder="Search articles" value="'+esc(S.q)+'" autocomplete="off"></label><button class="btn small">Search</button>'+(S.hits?'<button type="button" class="btn small ghost" data-kb-clear>Clear</button>':'')+'</form>';
  if(S.hits)return search+'<div class="stack"><strong>'+S.hits.length+' result'+(S.hits.length===1?'':'s')+' for "'+esc(S.q)+'"</strong>'+(S.hits.length?S.hits.map(function(h){return '<button type="button" class="card stack" data-kb-open="'+h.id+'" style="text-align:left;gap:4px;width:100%"><strong>'+esc(h.title)+'</strong><span class="muted">'+esc(cat(h.category_id))+'</span>'+(h.snippet?'<span class="muted">'+esc(h.snippet).replace(/\[([^\]]+)\]/g,'<mark>$1</mark>')+'</span>':'')+'</button>';}).join(''):'<div class="card"><p class="muted" style="margin:0">Nothing matches. Try other words.</p></div>')+'</div>';
  var chips=[['all','All']].concat((d.categories||[]).map(function(c){return [String(c.id),c.name];}));
  if(d.can_write||d.can_manage)chips.push(['mine','My drafts']);if(d.can_manage)chips.push(['archived','Archived']);
  var shown=arts.filter(function(a){if(S.cat==='mine')return a.status==='draft';if(S.cat==='archived')return a.status==='archived';if(a.status==='archived')return false;return S.cat==='all'||String(a.category_id)===S.cat;});
  // One row that scrolls sideways; more than two choices are a dropdown (1 Jan 2027).
  var pick=chips.length>2?'<label style="flex:none;display:flex"><span class="sr">Show articles</span><select data-kb-catsel aria-label="Show articles" style="width:auto;min-width:0;padding:7px 30px 7px 12px;border-radius:999px;font-size:14px">'+chips.map(function(c){return '<option value="'+esc(c[0])+'"'+(S.cat===c[0]?' selected':'')+'>'+esc(c[1])+'</option>';}).join('')+'</select></label>'
   :chips.map(function(c){return '<button class="btn small '+(S.cat===c[0]?'':'ghost')+'" data-kb-cat="'+esc(c[0])+'">'+esc(c[1])+'</button>';}).join('');
  var top='<style>.kb-xrow>*{flex:none;white-space:nowrap}.kb-xrow::-webkit-scrollbar{display:none}</style><div class="row kb-xrow lz-scrollrow" role="toolbar" aria-label="Knowledge" style="gap:8px;flex-wrap:nowrap;overflow-x:auto;-webkit-overflow-scrolling:touch;scrollbar-width:none;align-items:center;padding:2px 2px 6px;margin:0 -2px">'+pick+(d.can_write?'<button class="btn small" data-kb-new>New article</button>':'')+'</div>';
  var cats=d.can_manage?'<form id="kb-catf" class="card row" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><label style="flex:1;min-width:160px">New category<input name="name" required minlength="2" maxlength="60" placeholder="Client care"></label><button class="btn small ghost">Add category</button><p class="msg" role="status" hidden style="width:100%"></p></form>':'';
  var guide='<div class="card row between" style="gap:8px;flex-wrap:wrap"><span class="muted">Looking for what a button in HQ does?</span><button type="button" class="btn small ghost" data-go="help">How HQ works</button></div>';
  return search+top+(shown.length?'<div class="stack">'+shown.map(card).join('')+'</div>':'<div class="card"><p class="muted" style="margin:0">'+(arts.length?'Nothing here yet.':'No articles yet.'+(d.can_write?' Tap New article to write the first one.':' Articles your team writes will show here.'))+'</p></div>')+cats+guide;
 }
 function editor(){
  var a=S.edit||{};var copt='<option value="">No category</option>'+(S.data.categories||[]).map(function(c){return '<option value="'+c.id+'"'+(a.category_id===c.id?' selected':'')+'>'+esc(c.name)+'</option>';}).join('');
  return '<button class="btn small ghost" data-kb-back>Back</button><form id="kb-edit" class="card stack" data-lzf-keep="1"><strong>'+(a.id?'Edit article':'New article')+'</strong><label>Title<input name="title" required minlength="3" maxlength="160" value="'+esc(a.title||'')+'"></label><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:8px"><label>Category<select name="category">'+copt+'</select></label><label>Tags (separate with commas)<input name="tags" maxlength="320" value="'+esc((a.tags||[]).join(', '))+'" placeholder="refund, billing"></label></div><label>Article<textarea name="body" rows="14" required maxlength="50000">'+esc(a.body||'')+'</textarea></label><p class="muted" style="margin:0">Leave an empty line between paragraphs.'+(a.status==='published'?' This article is published, so your changes show to staff as soon as you save.':' New articles stay a draft until you publish them.')+'</p><p class="msg" role="status" hidden></p><button class="btn">'+(a.id?'Save changes':'Save draft')+'</button></form>';
 }
 function actions(a){
  var d=S.data,mine=a.author===d.me,mg=d.can_manage,b=[];
  if(a.status!=='archived'&&d.can_write&&(mine||mg))b.push('<button class="btn small ghost" data-kb-edit>Edit</button>');
  if(a.status==='draft'&&d.can_write&&(mine||mg))b.push('<button class="btn small" data-kb-move="published">Publish</button>');
  if(a.status==='published'&&d.can_write&&(mine||mg))b.push('<button class="btn small ghost" data-kb-move="draft">Unpublish</button>');
  if(a.status==='published'&&mg)b.push('<button class="btn small ghost" data-kb-pin="'+(a.pinned?'0':'1')+'">'+(a.pinned?'Unpin':'Pin to top')+'</button>');
  if(a.status!=='archived'&&mg)b.push('<button class="btn small ghost" data-kb-move="archived">Archive</button>');
  if(a.status==='archived'&&mg)b.push('<button class="btn small ghost" data-kb-move="draft">Restore</button>');
  return b.length?'<div class="row" style="gap:6px;flex-wrap:wrap">'+b.join('')+'</div>':'';
 }
 function reader(){var a=S.art;return '<button class="btn small ghost" data-kb-back>Back</button><article class="card stack"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">'+esc(a.title)+'</h3>'+(a.status!=='published'?'<span class="pill">'+esc(ST[a.status]||a.status)+'</span>':'')+'</div><div class="muted">'+esc([cat(a.category_id),'by '+(a.author_name||'a team member'),a.published_at?'published '+when(a.published_at):'',a.updated_at?'updated '+when(a.updated_at):''].filter(Boolean).join(' · '))+'</div>'+(a.tags&&a.tags.length?'<div>'+tagsOf(a.tags)+'</div>':'')+'<div>'+paras(a.body)+'</div>'+actions(a)+'</article>'+((a.history||[]).length?'<div class="card stack"><strong>History</strong>'+a.history.map(function(h){return '<div class="muted">'+esc(new Date(h.at).toLocaleString())+' · '+esc(EV[h.event]||h.event)+(h.by?' by '+esc(h.by):'')+(h.note?': '+esc(h.note):'')+'</div>';}).join('')+'</div>':'');}
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML='<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-kb-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  r.innerHTML=S.view==='edit'?editor():S.view==='read'&&S.art?reader():list();}
 function openArt(id){return rpc('kb_article_get',{id_:id}).then(function(a){S.art=a;S.view='read';paint();}).catch(function(e){UI.fail(friendly(e));});}
 function fail(f,x){var m=f.querySelector('.msg');if(m){LZ.setMsg(m,friendly(x),'err');m.hidden=false;}}
 function tagList(t){return String(t||'').split(',').map(function(x){return x.trim();}).filter(Boolean);}
 document.addEventListener('click',function(e){var b;if(!e.target.closest||!e.target.closest('#kb-root'))return;
  if((b=e.target.closest('[data-kb-cat]'))){S.cat=b.dataset.kbCat;paint();return;}
  if(e.target.closest('[data-kb-retry]')){open();return;}
  if(e.target.closest('[data-kb-clear]')){S.q='';S.hits=null;paint();return;}
  if(e.target.closest('[data-kb-new]')){S.edit={};S.view='edit';paint();return;}
  if(e.target.closest('[data-kb-back]')){S.view=S.edit&&S.edit.id&&S.art?'read':'list';S.edit=null;paint();return;}
  if((b=e.target.closest('[data-kb-open]'))){openArt(Number(b.dataset.kbOpen));return;}
  if(e.target.closest('[data-kb-edit]')){S.edit=Object.assign({},S.art);S.view='edit';paint();return;}
  if((b=e.target.closest('[data-kb-pin]'))){var pa=S.art;rpc('kb_article_pin',{id_:pa.id,pinned_:b.dataset.kbPin==='1'}).then(function(){UI.ok(b.dataset.kbPin==='1'?'Pinned to the top.':'Unpinned.');return load().then(function(){return openArt(pa.id);});}).catch(function(x){UI.fail(friendly(x));});return;}
  if((b=e.target.closest('[data-kb-move]'))){var a=S.art,to=b.dataset.kbMove,label=b.textContent,needs=(a.status==='published'&&to==='draft')||to==='archived';
   var go=function(v){return rpc('kb_article_move',{id_:a.id,to_:to,note_:v&&v.note||''});};
   var after=function(ok){if(ok)return load().then(function(){return openArt(a.id);});};
   if(needs)UI.ask({title:label+' "'+a.title+'"?',fields:[{name:'note',label:'Reason',type:'textarea',required:true,min:3}],action:label,run:go,done:'Article updated.'}).then(after);
   else UI.confirm({title:label+' "'+a.title+'"?',points:to==='published'?['Every member of staff who uses Knowledge can read it and find it in search.']:[],action:label,run:go,done:'Article updated.'}).then(after);}});
 document.addEventListener('submit',function(e){var f=e.target,v;
  if(f.id==='kb-search'){e.preventDefault();v=Object.fromEntries(new FormData(f));S.q=String(v.q||'').trim();if(S.q.length<2){S.hits=null;paint();return;}
   rpc('kb_search',{q_:S.q}).then(function(h){S.hits=h||[];paint();}).catch(function(x){UI.fail(friendly(x));});}
  else if(f.id==='kb-catf'){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('kb_category_add',{name_:v.name}).then(function(){UI.ok('Category added.');}).then(load).then(paint).catch(function(x){fail(f,x);});}
  else if(f.id==='kb-edit'){e.preventDefault();v=Object.fromEntries(new FormData(f));var id=S.edit&&S.edit.id||null;
   rpc('kb_article_save',{id_:id,title_:v.title,body_:v.body,category_id_:v.category?Number(v.category):null,tags_:tagList(v.tags)}).then(function(newId){S.edit=null;UI.ok(id?'Changes saved.':'Draft saved.');return load().then(function(){return openArt(newId||id);});}).catch(function(x){fail(f,x);});}});
 document.addEventListener('change',function(e){var t=e.target;if(!t||!t.hasAttribute||!t.hasAttribute('data-kb-catsel')||!root()||!root().contains(t))return;S.cat=t.value;paint();});
 window.LZKnowledge={open:open};
})();
