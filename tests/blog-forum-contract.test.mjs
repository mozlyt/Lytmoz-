import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),blog=read('../assets/blog-app.js'),forum=read('../assets/forum-app.js'),sql=read('../supabase/migrations/20261222050100_app24_25_blog_forum.sql');
function load(src,name){const ctx={document:{addEventListener(){},getElementById(){return null;}},Intl,Date};ctx.window=ctx;ctx.window.LZ={sb:{},esc:String,ui:{for(){return {};}}};vm.runInNewContext(src,ctx);return ctx.window[name];}
const fn=name=>{const i=sql.indexOf('function public.'+name+'(');assert.ok(i>0,name);return sql.slice(i,sql.indexOf('end $$',i));};

test('Blog and Forum are built apps in the catalogue, each with its own panel, route and script',()=>{
 assert.ok(admin.includes("[24, 'Blog', 'edit', ['blog']"));assert.ok(admin.includes("[25, 'Forum topics', 'chat', ['forum']"));
 for(const [k,root,g,src] of [['blog','blog-root','LZBlog','blog-app.js'],['forum','forum-root','LZForum','forum-app.js']]){
  assert.ok(admin.includes('data-panel="'+k+'"'));assert.ok(admin.includes('id="'+root+'"'));assert.ok(admin.includes('assets/'+src));
  assert.ok(admin.includes("tab === '"+k+"' && window."+g));assert.ok(admin.includes('data-go="'+k+'"'));}
});
test('Blog: permissions per step, publisher-only publishing, reasons for unpublish and archive',()=>{
 for(const k of ["('blog.view'","('blog.write'","('blog.publish'"])assert.ok(sql.includes(k));
 assert.match(sql,/\('blog\.publish','[^']+',24,'sensitive'\)/);
 for(const f of ['blog_context','blog_post_get','blog_category_add','blog_post_save','blog_post_move'])assert.match(fn(f),/public\.blog_can\('(view|write|publish)'\)/,f);
 const mv=fn('blog_post_move');
 assert.ok(mv.includes("to_='published' and pub then 'published'"));assert.ok(mv.includes("ev in ('unpublished','archived') and char_length(btrim(coalesce(note_,'')))<3"));
 assert.ok(mv.includes("perform public.gov_log('blog.'||ev"));
 const sv=fn('blog_post_save');assert.ok(sv.includes("p.author is distinct from auth.uid() or p.status='published'"));assert.ok(sv.includes("p.status='archived'"));
 assert.ok(sql.includes('before update or delete on public.hq_blog_events'));
});
test('Forum: open to staff only when the app is on and open to them, moderation needs forum.moderate and a reason',()=>{
 const o=fn('fr_open');assert.ok(o.includes('public.is_staff()'));assert.ok(o.includes('a.app_no=25 and a.is_enabled'));assert.ok(o.includes('public.gov_app_open_for(auth.uid(),25::smallint)'));
 for(const f of ['forum_context','forum_topic_add','forum_reply_add','forum_post_edit'])assert.ok(fn(f).includes('public.fr_open()'),f);
 const m=fn('forum_moderate');assert.ok(m.includes('public.fr_can_moderate()'));assert.ok(m.includes("action_ in ('close','hide') and char_length(btrim(coalesce(reason_,'')))<3"));assert.ok(m.includes("perform public.gov_log('forum.'||action_"));
 assert.ok(fn('forum_post_edit').includes('author=auth.uid() and not hidden'));
 const rp=fn('forum_reply_add');assert.ok(rp.includes("t.status<>'open'"));assert.ok(rp.includes('insert into public.hq_notifications'));assert.ok(rp.includes('t.author<>auth.uid()'));
 assert.ok(fn('forum_topic_add').includes('public.fr_rate_ok()'));
});
test('new tables have row-level security, are closed to direct access and are logged',()=>{
 for(const t of ['hq_blog_categories','hq_blog_posts','hq_blog_events','hq_forum_topics','hq_forum_replies']){
  assert.ok(sql.includes('alter table public.'+t+' enable row level security'),t);}
 for(const t of ['hq_blog_posts','hq_forum_topics','hq_forum_replies'])assert.ok(sql.includes('on public.'+t+' for each row execute function public.log_activity()'),t);
 assert.ok(sql.includes('revoke all on public.hq_blog_categories,public.hq_blog_posts,public.hq_blog_events from public,anon,authenticated'));
 assert.ok(sql.includes('revoke all on public.hq_forum_topics,public.hq_forum_replies from public,anon,authenticated'));
 assert.doesNotMatch(sql,/grant [^;]*to anon/);
});
test('Blog web address parts are made from titles the same way the database checks them',()=>{
 const B=load(blog,'LZBlog');const re=/^[a-z0-9]+(-[a-z0-9]+)*$/;
 for(const [t,want] of [['Massage & Recovery: Top 5 Tips!','massage-recovery-top-5-tips'],['  Café   Accra  ','cafe-accra'],['A--B','a-b']]){const s=B.slugify(t);assert.equal(s,want);assert.ok(re.test(s));}
 assert.ok(B.slugify('x'.repeat(200)).length<=80);
});
test('Blog says published articles show on lytmoz.com/blog/; screens use the shared dialogs only',()=>{
 assert.ok(blog.includes('Anyone can read it on lytmoz.com/blog/.'));assert.ok(!blog.includes('it is not shown on lytmoz.com'));assert.ok(blog.includes("LZ.ui.for('Blog', 'edit')"));assert.ok(forum.includes("LZ.ui.for('Forum', 'chat')"));
 for(const s of [blog,forum])assert.doesNotMatch(s,/(^|[^.\w])(prompt|alert|confirm)\s*\(/m);
});
