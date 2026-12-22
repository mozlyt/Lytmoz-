// App 25 — Forum: discussion topics and replies among HQ staff.
// Everyone who may use the app can start topics, reply and edit their own posts. Moderators pin, close and hide
// posts with a reason, which is kept in the security log. A topic's author gets a bell alert when someone replies.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Forum', 'chat');
 var S={data:null,error:null,topic:null,cat:'All',composing:false};
 var CATS=['General','Questions','Ideas','Announcements','Wins'];
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'The Forum needs its database update before it can be used.';if(/42501|permission/i.test(m)&&!/[.!?]$/.test(m))return 'Your account does not have permission to do that in the Forum.';return m;}
 function root(){return document.getElementById('forum-root');}
 function load(){return rpc('forum_context',{topic_id_:S.topic}).then(function(d){S.data=d;S.error=null;},function(e){S.error=friendly(e);if(S.topic){S.topic=null;}});}
 function open(){S.topic=null;S.composing=false;var r=root();if(r)r.innerHTML='<p class="muted">Loading the Forum…</p>';load().then(paint);}
 function ago(t){var s=Math.max(0,(Date.now()-new Date(t).getTime())/1000);if(s<60)return 'just now';if(s<3600)return Math.floor(s/60)+' min ago';if(s<86400)return Math.floor(s/3600)+' h ago';return new Date(t).toLocaleDateString();}
 function text(t){return '<p style="margin:0;white-space:pre-wrap">'+esc(t)+'</p>';}
 function list(){
  var ts=(S.data.topics||[]).filter(function(t){return S.cat==='All'||t.category===S.cat;});
  var compose=S.composing?'<form id="fr-new" class="card stack" data-lzf-keep="1"><strong>Start a topic</strong><label>Title<input name="title" required minlength="3" maxlength="160"></label><label>Category<select name="category">'+CATS.map(function(c){return '<option>'+c+'</option>';}).join('')+'</select></label><label>Message<textarea name="body" rows="5" required maxlength="10000"></textarea></label><p class="msg" role="status" hidden></p><div class="row" style="gap:8px"><button class="btn">Post topic</button><button type="button" class="btn ghost" data-fr-cancel>Cancel</button></div></form>':'';
  return '<div class="row between" style="gap:8px;flex-wrap:wrap"><div class="row" style="gap:6px;flex-wrap:wrap">'+['All'].concat(CATS).map(function(c){return '<button class="btn small '+(S.cat===c?'':'ghost')+'" data-fr-cat="'+esc(c)+'">'+esc(c)+'</button>';}).join('')+'</div>'+(S.composing?'':'<button class="btn small" data-fr-compose>New topic</button>')+'</div>'+compose+
   (ts.length?'<div class="stack">'+ts.map(function(t){return '<button type="button" class="card stack" data-fr-open="'+t.id+'" style="text-align:left;gap:4px;width:100%"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+esc(t.title)+'</strong><span class="pill">'+t.reply_count+' '+(t.reply_count===1?'reply':'replies')+'</span></div><span class="muted">'+esc([t.pinned?'Pinned':'',t.category,t.author_name,'active '+ago(t.last_activity_at),t.status==='closed'?'closed':'',t.hidden?'hidden':''].filter(Boolean).join(' · '))+'</span></button>';}).join('')+'</div>':'<div class="card"><p class="muted" style="margin:0">No topics here yet. Start one to get the conversation going.</p></div>');
 }
 function modBtns(kind,x){if(!S.data.can_moderate)return '';var b=[];
  if(kind==='topic'){b.push(x.pinned?['unpin','Unpin']:['pin','Pin']);b.push(x.status==='open'?['close','Close']:['reopen','Reopen']);}
  b.push(x.hidden?['show','Show again']:['hide','Hide']);
  return b.map(function(a){return '<button class="btn small ghost" data-fr-mod="'+a[0]+'" data-kind="'+kind+'" data-id="'+x.id+'">'+a[1]+'</button>';}).join('');}
 function topicView(){var t=S.data.topic,me=S.data.me;
  var head='<button class="btn small ghost" data-fr-back>All topics</button><article class="card stack"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">'+esc(t.title)+'</h3><span class="pill">'+esc(t.category)+'</span></div><div class="muted">'+esc([t.author_name,ago(t.created_at),t.edited_at?'edited':'',t.status==='closed'?'closed':'',t.pinned?'pinned':''].filter(Boolean).join(' · '))+'</div>'+(t.hidden?'<p class="msg err" style="margin:0">Hidden by a moderator'+(t.moderation_note?': '+esc(t.moderation_note):'')+'</p>':t.status==='closed'&&t.moderation_note?'<p class="muted" style="margin:0">Closed: '+esc(t.moderation_note)+'</p>':'')+text(t.body)+'<div class="row" style="gap:6px;flex-wrap:wrap">'+(t.author===me&&!t.hidden?'<button class="btn small ghost" data-fr-edit="topic" data-id="'+t.id+'">Edit</button>':'')+modBtns('topic',t)+'</div></article>';
  var reps=(t.replies||[]).map(function(r){return '<article class="card stack" style="gap:6px"><div class="muted">'+esc([r.author_name,ago(r.created_at),r.edited_at?'edited':''].filter(Boolean).join(' · '))+'</div>'+(r.hidden?'<p class="msg err" style="margin:0">Hidden by a moderator'+(r.moderation_note?': '+esc(r.moderation_note):'')+'</p>':'')+text(r.body)+'<div class="row" style="gap:6px;flex-wrap:wrap">'+(r.author===me&&!r.hidden?'<button class="btn small ghost" data-fr-edit="reply" data-id="'+r.id+'">Edit</button>':'')+modBtns('reply',r)+'</div></article>';}).join('');
  var form=t.status==='open'&&!t.hidden?'<form id="fr-reply" class="card stack"><label>Your reply<textarea name="body" rows="3" required maxlength="5000"></textarea></label><p class="msg" role="status" hidden></p><button class="btn">Reply</button></form>':'<div class="card"><p class="muted" style="margin:0">This topic is closed to new replies.</p></div>';
  return head+'<div class="stack">'+(reps||'<p class="muted">No replies yet.</p>')+'</div>'+form;}
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML='<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-fr-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  r.innerHTML=(S.topic&&S.data.topic?topicView():list())+'<div class="card"><strong>Who can read this</strong><p class="muted" style="margin:0">The Forum is for HQ staff only. Clients and the public cannot see it.</p></div>';}
 function find(kind,id){var t=S.data.topic;if(!t)return null;if(kind==='topic')return t;return (t.replies||[]).filter(function(x){return x.id===id;})[0];}
 function fail(f,x){var m=f.querySelector('.msg');if(m){LZ.setMsg(m,friendly(x),'err');m.hidden=false;}}
 function reload(){return load().then(paint);}
 document.addEventListener('click',function(e){var b;
  if((b=e.target.closest('[data-fr-cat]'))){S.cat=b.dataset.frCat;paint();return;}
  if(e.target.closest('[data-fr-retry]')){open();return;}
  if(e.target.closest('[data-fr-compose]')){S.composing=true;paint();return;}
  if(e.target.closest('[data-fr-cancel]')){S.composing=false;paint();return;}
  if(e.target.closest('[data-fr-back]')){S.topic=null;reload();return;}
  if((b=e.target.closest('[data-fr-open]'))){S.topic=Number(b.dataset.frOpen);reload();return;}
  if((b=e.target.closest('[data-fr-edit]'))){var k=b.dataset.frEdit,id=Number(b.dataset.id),x=find(k,id);if(!x)return;
   UI.ask({title:k==='topic'?'Edit your topic':'Edit your reply',fields:(k==='topic'?[{name:'title',label:'Title',required:true,min:3,maxlength:160,value:x.title}]:[]).concat([{name:'body',label:'Message',type:'textarea',rows:6,required:true,maxlength:k==='topic'?10000:5000,value:x.body}]),action:'Save',
    run:function(v){return rpc('forum_post_edit',{kind_:k,id_:id,title_:v.title||null,body_:v.body});},done:'Saved.'}).then(function(v){if(v)return reload();});return;}
  if((b=e.target.closest('[data-fr-mod]'))){var a=b.dataset.frMod,kind=b.dataset.kind,mid=Number(b.dataset.id),needs=a==='close'||a==='hide';
   var go=function(v){return rpc('forum_moderate',{kind_:kind,id_:mid,action_:a,reason_:v&&v.reason||''});};
   var label=b.textContent+' this '+kind;
   (needs?UI.ask({title:label+'?',fields:[{name:'reason',label:'Reason (kept in the security log and shown on the post)',type:'textarea',required:true,min:3}],action:b.textContent,run:go,done:'Done.'})
    :UI.confirm({title:label+'?',action:b.textContent,run:go,done:'Done.'})).then(function(v){if(v)return reload();});}});
 document.addEventListener('submit',function(e){var f=e.target,v;
  if(f.id==='fr-new'){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('forum_topic_add',{title_:v.title,category_:v.category,body_:v.body}).then(function(id){S.composing=false;S.topic=id;UI.ok('Topic posted.');return reload();}).catch(function(x){fail(f,x);});}
  else if(f.id==='fr-reply'){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('forum_reply_add',{topic_id_:S.topic,body_:v.body}).then(function(){UI.ok('Reply posted.');return reload();}).catch(function(x){fail(f,x);});}});
 window.LZForum={open:open};
})();
