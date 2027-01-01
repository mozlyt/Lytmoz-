// App 24 — Blog: articles from draft to review to published, with categories and a full history.
// Writers draft and send for review; publishers publish, unpublish and archive. Published articles show on lytmoz.com/blog/:
// drafts and articles in review stay inside HQ.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Blog', 'edit');
 var S={data:null,error:null,filter:'all',view:'list',post:null,edit:null};
 var ST={draft:'Draft',review:'In review',published:'Published',archived:'Archived'};
 var EV={created:'Created',edited:'Edited',sent_for_review:'Sent for review',sent_back:'Sent back to draft',published:'Published',unpublished:'Unpublished',archived:'Archived',restored:'Restored to draft',scheduled:'Publish day set',unscheduled:'Publish day taken off'};
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'Blog needs its database update before it can be used.';if(/42501|permission/i.test(m)&&!/[.!?]$/.test(m))return 'Your account does not have permission to do that in the Blog.';return m;}
 function root(){return document.getElementById('blog-root');}
 function load(){return rpc('blog_context').then(function(d){S.data=d;S.error=null;},function(e){S.error=friendly(e);});}
 function open(){S.view='list';S.post=null;S.edit=null;var r=root();if(r)r.innerHTML='<p class="muted">Loading articles…</p>';load().then(paint);}
 // A web address part from a title: small letters, numbers and single dashes.
 function slugify(t){return String(t||'').normalize('NFKD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-+|-+$/g,'').slice(0,80).replace(/-+$/,'');}
 function when(t){return t?new Date(t).toLocaleString():'';}
 function cat(id){var c=(S.data.categories||[]).filter(function(x){return x.id===id;})[0];return c?c.name:'';}
 function paras(t){return String(t||'').split(/\n{2,}/).map(function(p){return '<p style="margin:0 0 10px;white-space:pre-wrap">'+esc(p)+'</p>';}).join('');}
 function list(){
  var ps=(S.data.posts||[]).filter(function(p){return S.filter==='all'?p.status!=='archived':p.status===S.filter;});
  var top='<div class="row between" style="gap:8px;align-items:center;flex-wrap:nowrap"><div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Show articles" style="flex:1 1 auto;min-width:0">'+[['all','All'],['draft','Drafts'],['review','In review'],['published','Published'],['archived','Archived']].map(function(f){var n=f[0]==='all'?(S.data.posts||[]).filter(function(p){return p.status!=='archived';}).length:(S.data.posts||[]).filter(function(p){return p.status===f[0];}).length;return '<button class="btn small '+(S.filter===f[0]?'':'ghost')+'" data-bl-filter="'+f[0]+'">'+f[1]+' ('+n+')</button>';}).join('')+'</div>'+(S.data.can_write?'<button class="btn small" data-bl-new style="flex:none;white-space:nowrap">New article</button>':'')+'</div>';
  var cats=S.data.can_publish?'<form id="bl-cat" class="card row" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><label style="flex:1;min-width:160px">New category<input name="name" required maxlength="60" placeholder="Wellness tips"></label><button class="btn small ghost">Add category</button><p class="msg" role="status" hidden style="width:100%"></p></form>':'';
  return top+(ps.length?'<div class="stack">'+ps.map(function(p){return '<button type="button" class="card stack" data-bl-open="'+p.id+'" style="text-align:left;gap:4px;width:100%"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+esc(p.title)+'</strong><span class="pill">'+esc(ST[p.status]||p.status)+'</span></div>'+(p.publish_at?'<span class="muted" style="font-size:13px">Goes out '+esc(when(p.publish_at))+'</span>':'')+'<span class="muted">'+esc([cat(p.category_id),p.author_name,(p.words||0)+' words','updated '+when(p.updated_at)].filter(Boolean).join(' · '))+'</span>'+(p.excerpt?'<span class="muted">'+esc(p.excerpt)+'</span>':'')+'</button>';}).join('')+'</div>':'<div class="card"><p class="muted" style="margin:0">'+(S.filter==='all'?'No articles yet.'+(S.data.can_write?' Tap New article to write the first one.':''):'Nothing here.')+'</p></div>')+cats;
 }
 function editor(){
  var p=S.edit||{};var copt='<option value="">No category</option>'+(S.data.categories||[]).map(function(c){return '<option value="'+c.id+'"'+(p.category_id===c.id?' selected':'')+'>'+esc(c.name)+'</option>';}).join('');
  return '<button class="btn small ghost" data-bl-back>Back</button><form id="bl-edit" class="card stack" data-lzf-keep="1"><strong>'+(p.id?'Edit article':'New article')+'</strong><label>Title<input name="title" required minlength="3" maxlength="160" value="'+esc(p.title||'')+'"></label><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:8px"><label>Web address part<input name="slug" required maxlength="80" pattern="[a-z0-9]+(-[a-z0-9]+)*" value="'+esc(p.slug||'')+'" data-bl-slug="'+(p.id?'kept':'auto')+'"></label><label>Category<select name="category">'+copt+'</select></label></div><label>Short summary (optional)<textarea name="excerpt" rows="2" maxlength="300">'+esc(p.excerpt||'')+'</textarea></label><label>Article<textarea name="body" rows="12" required maxlength="50000">'+esc(p.body||'')+'</textarea></label><p class="muted" style="margin:0">Leave an empty line between paragraphs.'+(p.status==='published'?' This article is published, so your changes show to readers as soon as you save.':'')+'</p><p class="msg" role="status" hidden></p><button class="btn">'+(p.id?'Save changes':'Save draft')+'</button></form>';
 }
 function actions(p){
  var d=S.data,mine=p.author===d.me,pub=d.can_publish,b=[];
  if(p.status!=='archived'&&(pub||(mine&&p.status!=='published'&&d.can_write)))b.push('<button class="btn small ghost" data-bl-edit>Edit</button>');
  if(p.status==='draft'&&(mine||pub)&&d.can_write)b.push('<button class="btn small ghost" data-bl-move="review">Send for review</button>');
  if(p.status==='review'&&(mine||pub)&&d.can_write)b.push('<button class="btn small ghost" data-bl-move="draft">Back to draft</button>');
  if((p.status==='draft'||p.status==='review')&&pub)b.push('<button class="btn small" data-bl-move="published">Publish</button>','<button class="btn small ghost" data-bl-when>'+(dayOf(p)?'Change the day':'Publish on a day')+'</button>');
  if((p.status==='draft'||p.status==='review')&&pub&&dayOf(p))b.push('<button class="btn small ghost" data-bl-when-off>Take the day off</button>');
  if(p.status==='published'&&pub)b.push('<button class="btn small ghost" data-bl-move="draft">Unpublish</button>');
  if(p.status!=='archived'&&pub)b.push('<button class="btn small ghost" data-bl-move="archived">Archive</button>');
  if(p.status==='archived'&&pub)b.push('<button class="btn small ghost" data-bl-move="draft">Restore</button>');
  return (dayOf(p)&&(p.status==='draft'||p.status==='review')?'<p class="msg" style="margin:0">Goes out on its own '+esc(when(dayOf(p)))+'.</p>':'')+(b.length?'<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Article actions">'+b.join('')+'</div>':'');
 }
 // the day an article goes out by itself (1 Jan 2027); only a publisher sets it
 function dayOf(p){var x=(S.data.posts||[]).filter(function(y){return y.id===p.id;})[0];return x&&x.publish_at||null;}
 function localDT(d){return new Date(d.getTime()-d.getTimezoneOffset()*60000).toISOString().slice(0,16);}
 function reader(){var p=S.post;return '<button class="btn small ghost" data-bl-back>Back</button><article class="card stack"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">'+esc(p.title)+'</h3><span class="pill">'+esc(ST[p.status]||p.status)+'</span></div><div class="muted">'+esc([cat(p.category_id),p.author_name,p.published_at?'published '+when(p.published_at):''].filter(Boolean).join(' · '))+'</div>'+(p.excerpt?'<p class="muted" style="margin:0"><em>'+esc(p.excerpt)+'</em></p>':'')+'<div>'+paras(p.body)+'</div>'+actions(p)+'</article><div class="card stack"><strong>History</strong>'+(p.history||[]).map(function(h){return '<div class="muted">'+esc(when(h.at))+' · '+esc(EV[h.event]||h.event)+(h.by?' by '+esc(h.by):'')+(h.note?': '+esc(h.note):'')+'</div>';}).join('')+'</div>';}
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML='<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-bl-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  r.innerHTML=(S.view==='edit'?editor():S.view==='read'&&S.post?reader():list())+'<div class="card"><strong>Where articles show</strong><p class="muted" style="margin:0">Drafts and articles in review stay inside HQ. Publishing puts the article on the public blog at lytmoz.com/blog/; unpublish or archive takes it off again. A publisher can also set a day, and the article goes out by itself then.</p></div>';}
 function openPost(id){return rpc('blog_post_get',{id_:id}).then(function(p){S.post=p;S.view='read';paint();}).catch(function(e){UI.fail(friendly(e));});}
 function fail(f,x){var m=f.querySelector('.msg');if(m){LZ.setMsg(m,friendly(x),'err');m.hidden=false;}}
 document.addEventListener('input',function(e){var t=e.target;if(t.name==='title'&&t.form&&t.form.id==='bl-edit'){var s=t.form.querySelector('[name="slug"]');if(s&&s.dataset.blSlug==='auto')s.value=slugify(t.value);}else if(t.name==='slug'&&t.form&&t.form.id==='bl-edit')t.dataset.blSlug='kept';});
 document.addEventListener('click',function(e){var b;
  if((b=e.target.closest('[data-bl-filter]'))){S.filter=b.dataset.blFilter;paint();return;}
  if(e.target.closest('[data-bl-retry]')){open();return;}
  if(e.target.closest('[data-bl-new]')){S.edit={};S.view='edit';paint();return;}
  if(e.target.closest('[data-bl-back]')){S.view=S.edit&&S.edit.id&&S.post?'read':'list';S.edit=null;paint();return;}
  if((b=e.target.closest('[data-bl-open]'))){openPost(Number(b.dataset.blOpen));return;}
  if(e.target.closest('[data-bl-edit]')){S.edit=Object.assign({},S.post);S.view='edit';paint();return;}
  if(e.target.closest('[data-bl-when]')){var q=S.post,d0=dayOf(q)?new Date(dayOf(q)):new Date(Date.now()+86400000);if(!dayOf(q))d0.setHours(9,0,0,0);
   UI.ask({title:'Publish "'+q.title+'" on a day',fields:[{name:'at',label:'Day and time',type:'datetime-local',required:true,value:localDT(d0)}],action:'Set the day',
    run:function(v){var at=new Date(v.at);if(isNaN(at)||at.getTime()<Date.now()+5*60000)return Promise.reject(new Error('Choose a time at least a few minutes from now.'));return rpc('blog_post_schedule',{id_:q.id,at_:at.toISOString()});},done:'It goes out on its own at that time.'})
    .then(function(ok){if(ok)return load().then(function(){return openPost(q.id);});});return;}
  if(e.target.closest('[data-bl-when-off]')){var q2=S.post;UI.confirm({title:'Take the publish day off "'+q2.title+'"?',points:['It stays as it is and does not go out by itself.'],action:'Take it off',run:function(){return rpc('blog_post_schedule',{id_:q2.id,at_:null});},done:'The day is taken off.'})
    .then(function(ok){if(ok)return load().then(function(){return openPost(q2.id);});});return;}
  if((b=e.target.closest('[data-bl-move]'))){var p=S.post,to=b.dataset.blMove,label=b.textContent,needs=(p.status==='published'&&to==='draft')||to==='archived';
   var go=function(v){return rpc('blog_post_move',{id_:p.id,to_:to,note_:v&&v.note||''});};
   var after=function(ok){if(ok)return load().then(function(){return openPost(p.id);});};
   if(needs)UI.ask({title:label+' "'+p.title+'"?',fields:[{name:'note',label:'Reason',type:'textarea',required:true,min:3}],action:label,run:go,done:'Article updated.'}).then(after);
   else UI.confirm({title:label+' "'+p.title+'"?',points:to==='published'?['It becomes the final version that staff with Blog access can read.','Anyone can read it on lytmoz.com/blog/.']:[],action:label,run:go,done:'Article updated.'}).then(after);}});
 document.addEventListener('submit',function(e){var f=e.target,v;
  if(f.id==='bl-cat'){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('blog_category_add',{name_:v.name}).then(function(){UI.ok('Category added.');}).then(load).then(paint).catch(function(x){fail(f,x);});}
  else if(f.id==='bl-edit'){e.preventDefault();v=Object.fromEntries(new FormData(f));var id=S.edit&&S.edit.id||null;
   rpc('blog_post_save',{id_:id,title_:v.title,slug_:v.slug,excerpt_:v.excerpt,body_:v.body,category_id_:v.category?Number(v.category):null}).then(function(newId){S.edit=null;UI.ok(id?'Changes saved.':'Draft saved.');return load().then(function(){return openPost(newId||id);});}).catch(function(x){fail(f,x);});}});
 window.LZBlog={open:open,slugify:slugify};
})();
