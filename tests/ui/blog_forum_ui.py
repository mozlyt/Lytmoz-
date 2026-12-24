# Browser checks: App 24 Blog and App 25 Forum: HQ (owner; staff with and without the keys), the public page /blog/,
# and the portal's Community (a client; a client whose topic was hidden). Data from the real functions (tests/ui/blog-forum-stub.js). Serve the repo on :8765 first.
import asyncio, json, sys, hashlib, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BF=open('tests/ui/blog-forum-stub.js').read()
ADMIN=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+BF
PORTAL=open('tests/ui/client-stub.js').read()+"\n"+BF
PUBLIC=BF
SHOT='docs/evidence/blog-forum'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
DLG="()=>{var d=document.querySelector('.lz-dlg-wrap:not(.out) .lz-dlg');return d?d.innerText:''}"
ROWBTN="([p,t,a])=>{var r=[...document.querySelectorAll('[data-panel=\"'+p+'\"] .lzf-row')].find(x=>x.querySelector('summary').textContent.includes(t));if(!r)return 'no row';var b=r.querySelector(a);if(!b)return 'no button';r.open=true;b.click();return 'ok'}"
HAS="([p,t,a])=>{var r=[...document.querySelectorAll('[data-panel=\"'+p+'\"] .lzf-row')].find(x=>x.querySelector('summary').textContent.includes(t));return !!(r&&r.querySelector(a))}"
ONEROW="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');var t=p&&p.querySelector('.lzf-tabs,.own-tabs');if(!t)return 'no tabs';if(p.querySelector('.lzf-actions'))return 'stacked';var ys=[...t.children].filter(c=>!c.classList.contains('lzf-tab-sep')&&c.offsetParent).map(c=>Math.round(c.getBoundingClientRect().top+c.offsetHeight/2));return ys.every(y=>Math.abs(y-ys[0])<6)?'ok':'wrapped'}"
FIELDS="()=>{var f=document.querySelector('.lz-dlg form');return f?[...f.elements].map(e=>e.name).filter(Boolean):[]}"
OPTS="(n)=>{var e=document.querySelector('.lz-dlg form').elements[n];return e?[...e.options].map(o=>o.textContent):[]}"
async def page(b, vp, dsf, url, stub, role=None, perms=None, dcrole=None, bad=False):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf,service_workers="block"); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if dcrole: await pg.add_init_script("window.__BFROLE='"+dcrole+"';")
  if bad: await pg.add_init_script("window.__BFEMPTY=true;")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/formsubmit.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=stub, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/"+url); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def dialog_submit(pg, values):
  await pg.wait_for_selector('.lz-dlg form', timeout=4000)
  for k,v in values.items():
    await pg.evaluate("([k,v])=>{var f=document.querySelector('.lz-dlg form');var e=f.elements[k];if(e){e.value=v;e.dispatchEvent(new Event('input',{bubbles:true}));}}", [k,v])
  await pg.evaluate("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(800)
async def draw(pg):
  box=await pg.evaluate("()=>{var r=document.querySelector('[data-sg-canvas]').getBoundingClientRect();return [r.left,r.top,r.width,r.height]}")
  x,y,w,h=box; await pg.mouse.move(x+w*0.1,y+h*0.6); await pg.mouse.down()
  for i in range(1,25): await pg.mouse.move(x+w*(0.1+i*0.03), y+h*(0.6-0.3*((i%6)/6)))
  await pg.mouse.up()
IMGB=bytes.fromhex('89504e470d0a1a0a0000000d4948445200000001000000010806000000') + b'\x00'*40
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      # ================================================================ owner: Blog
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      ok(f"{name} owner: Apps 24 and 25 are working tiles on Home", await ev("!!document.querySelector('.hl-app[data-go=\"blog\"]:not(.planned)')&&!!document.querySelector('.hl-app[data-go=\"forum\"]:not(.planned)')"))
      ok(f"{name} owner: Needs you shows the forum question waiting for an answer", await ev("()=>document.body.textContent.includes('Forum topics waiting for an answer: 1')"))
      await ev(GO,"blog"); await pg.wait_for_timeout(1200); t=await ev(TXT,'blog')
      ok(f"{name} owner: Published shows the live post with its web address and word count", '5 signs your business needs a website' in t and '/blog/?p=5-signs-your-business-needs-a-website' in t and 'words' in t, t[:400])
      ok(f"{name} owner: tabs and buttons share one sideways line", await ev(ONEROW,'blog')=='ok', await ev(ONEROW,'blog'))
      ok(f"{name} owner: a live post offers View on site, Back to draft, Hide and Add cover", all([await ev(HAS,['blog','5 signs','a[href="/blog/?p=5-signs-your-business-needs-a-website"]']), await ev(HAS,['blog','5 signs','[data-bg-act="draft"]']), await ev(HAS,['blog','5 signs','[data-bg-act="hide"]']), await ev(HAS,['blog','5 signs','[data-bg-act="cover"]'])]))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-blog.png", full_page=True)
      await ev(CLICK,'[data-panel="blog"] [data-bg-tab="draft"]'); await pg.wait_for_timeout(300)
      ok(f"{name} owner: Drafts shows the unfinished post", 'Draft: pricing your services' in await ev(TXT,'blog'))
      await ev(CLICK,'[data-panel="blog"] [data-bg-act="new"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      ok(f"{name} owner: a new post asks title, web address, summary, text and byline, and says it starts as a draft", await ev(FIELDS)==['t','s','m','b','y'] and 'Nothing appears on the site until you publish' in await ev(DLG), await ev(FIELDS))
      await dialog_submit(pg,{'t':'Why WhatsApp ordering works','m':'A short summary.','b':'Customers already use WhatsApp.\n\n## Start small\n- One menu\n- One price list','y':'Mensah'})
      call=await ev(LAST,'bg_save'); a=call and call[1] or {}
      ok(f"{name} owner: Save sends a new draft", a.get('post_') is None and a.get('title_')=='Why WhatsApp ordering works' and a.get('byline_')=='Mensah' and '## Start small' in a.get('body_',''), call)
      await ev(ROWBTN,['blog','Draft: pricing','[data-bg-act="publish"]']); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      ok(f"{name} owner: publishing says it appears on lytmoz.com/blog for everyone", 'lytmoz.com/blog for everyone' in await ev(DLG))
      await dialog_submit(pg,{}); call=await ev(LAST,'bg_status'); ok(f"{name} owner: Publish sends published", call and call[1].get('status_')=='published', call)
      await ev(CLICK,'[data-panel="blog"] [data-bg-tab="published"]'); await pg.wait_for_timeout(300)
      async with pg.expect_file_chooser() as fc:
        await ev(ROWBTN,['blog','5 signs','[data-bg-act="cover"]'])
      ch=await fc.value; await ch.set_files({'name':'Spa front.png','mimeType':'image/png','buffer':IMGB}); await pg.wait_for_selector('.lz-dlg form', timeout=4000); await dialog_submit(pg,{})
      up=await ev("()=>(window.__STORE||[]).filter(x=>x[0]==='upload').pop()"); cv=await ev(LAST,'bg_cover')
      ok(f"{name} owner: a cover picture goes to the public picture area under the post, without overwriting", up and up[1]=='blog-images' and up[2].startswith('c/') and up[2].endswith('Spa_front.png') and up[3]=='image/png' and up[5] is False and cv and cv[1].get('path_')==up[2], [up,cv])
      async with pg.expect_file_chooser() as fc:
        await ev(ROWBTN,['blog','5 signs','[data-bg-act="cover"]'])
      ch=await fc.value; await ch.set_files({'name':'notes.pdf','mimeType':'application/pdf','buffer':b'%PDF'}); await pg.wait_for_timeout(500)
      ok(f"{name} owner: only pictures can be covers", 'Pictures only' in await ev(DLG), await ev(DLG))
      await pg.evaluate("()=>{var b=[...document.querySelectorAll('.lz-dlg button')].find(x=>/OK|Close|Got it/.test(x.textContent));b&&b.click()}"); await pg.wait_for_timeout(300)
      # ================================================================ owner: Forum
      await ev(GO,"forum"); await pg.wait_for_timeout(1000); t=await ev(TXT,'forum')
      ok(f"{name} owner: Waiting shows the unanswered salon question", 'Is Facebook or Google better for a salon?' in t and 'waiting for the team' in t and 'How long does a website take' not in t, t[:400])
      ok(f"{name} owner: Forum tabs and buttons share one sideways line", await ev(ONEROW,'forum')=='ok', await ev(ONEROW,'forum'))
      await ev(CLICK,'[data-panel="forum"] [data-fm-tab="hidden"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'forum')
      ok(f"{name} owner: Hidden shows the advert with its reason", 'Buy cheap followers here' in t and 'Advertising is not allowed' in t, t[:300])
      await ev(CLICK,'[data-panel="forum"] [data-fm-tab="all"]'); await pg.wait_for_timeout(300)
      await ev(ROWBTN,['forum','How long does a website take','[data-fm-act="open"]']); await pg.wait_for_timeout(800); t=await ev(TXT,'forum')
      ok(f"{name} owner: a topic shows the question, the partner's reply and the team's answer", 'Kofi C.' in t and 'Adwoa P. · partner' in t and 'Lytmoz team · Mana' in t and '10 to 15 working days' in t, t[:500])
      ok(f"{name} owner: the team's answer is marked", await ev("()=>document.querySelectorAll('[data-panel=\"forum\"] .fm-post.team').length")==1)
      await pg.screenshot(path=f"{SHOT}/{name}-owner-forum-topic.png", full_page=True)
      await ev(CLICK,'[data-panel="forum"] [data-fm-act="reply"]'); await dialog_submit(pg,{'b':'Send us your photos on WhatsApp.'})
      call=await ev(LAST,'fm_reply'); ok(f"{name} owner: Reply as the team sends the reply", call and call[1].get('body_')=='Send us your photos on WhatsApp.', call)
      await ev(CLICK,'[data-panel="forum"] [data-fm-act="mod"][data-a="lock"]'); await pg.wait_for_timeout(400)
      call=await ev(LAST,'fm_moderate'); ok(f"{name} owner: Lock locks the topic", call and call[1].get('kind_')=='topic' and call[1].get('action_')=='lock', call)
      await ev(CLICK,'[data-panel="forum"] [data-fm-act="mod"][data-k="post"][data-a="hide"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      ok(f"{name} owner: hiding a reply asks for a reason the author will see", 'author sees' in await ev(DLG) and await ev(FIELDS)==['r'])
      await dialog_submit(pg,{'r':'Off topic'}); call=await ev(LAST,'fm_moderate'); ok(f"{name} owner: … and sends it", call and call[1].get('kind_')=='post' and call[1].get('action_')=='hide' and call[1].get('reason_')=='Off topic', call)
      await ev(CLICK,'[data-panel="forum"] [data-fm-act="back"]'); await pg.wait_for_timeout(600)
      ok(f"{name} owner: back to the topic list", 'All topics' in await ev(TXT,'forum') and await ev("!document.querySelector('[data-panel=\"forum\"] [data-fm-act=\"back\"]')"))
      ok(f"{name} owner: no page errors or browser pop-ups", not errs, errs[:2]); await ctx.close()
      # ================================================================ staff menus
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN,'staff',['blog.manage','forum.moderate']); ev=pg.evaluate
      menu=await ev("()=>[...document.querySelectorAll('.ws-b[data-go]')].map(x=>x.dataset.go)")
      ok(f"{name} staff with the keys: Blog and Forum are in the menu", 'blog' in menu and 'forum' in menu, menu[:16]); await ctx.close()
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN,'staff',[]); ev=pg.evaluate
      menu=await ev("()=>[...document.querySelectorAll('.ws-b[data-go]')].map(x=>x.dataset.go)")
      ok(f"{name} staff without them: neither is in the menu", 'blog' not in menu and 'forum' not in menu, menu[:16]); await ctx.close()
      # ================================================================ public blog page
      ctx,pg,errs=await page(b,vp,dsf,'blog/index.html',PUBLIC,dcrole='anon'); ev=pg.evaluate
      t=await ev("document.getElementById('blog').innerText")
      ok(f"{name} visitor: /blog/ lists the published post, and no draft", '5 signs your business needs a website' in t and 'Most customers look you up' in t and 'pricing your services' not in t, t[:300])
      ok(f"{name} visitor: the blog is in the footer", await ev("!!document.querySelector('footer a[href=\"/blog/\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-public-blog.png", full_page=True)
      await pg.click('.post-card'); await pg.wait_for_timeout(1500); t=await ev("document.getElementById('blog').innerText")
      ok(f"{name} visitor: a post opens at /blog/?p=…", 'p=5-signs-your-business-needs-a-website' in pg.url and 'The signs' in t and 'By Lytmoz' in t, [pg.url, t[:200]])
      ok(f"{name} visitor: headings, lists, bold and https links are formatted", await ev("()=>{var a=document.querySelector('.article .body');return !!(a.querySelector('h2')&&a.querySelectorAll('li').length===3&&a.querySelector('strong')&&a.querySelector('a[href=\"https://lytmoz.com/services/\"][rel~=noopener]'))}"))
      ok(f"{name} visitor: a script typed into a post is shown as text, never run", await ev("()=>!document.querySelector('.article script')&&document.querySelector('.article .body').textContent.includes('<script>alert(1)</script>')") and not errs, errs[:2])
      ok(f"{name} visitor: the page title, description and article data describe the post", (await pg.title()).startswith('5 signs your business needs a website') and await ev("()=>document.querySelector('meta[name=description]').content.startsWith('Most customers') && JSON.parse([...document.querySelectorAll('script[type=\"application/ld+json\"]')].pop().textContent)['@type']==='BlogPosting'"))
      await pg.screenshot(path=f"{SHOT}/{name}-public-post.png", full_page=True)
      await pg.goto("http://localhost:8765/blog/index.html?p=not-a-real-post"); await pg.wait_for_timeout(1500)
      ok(f"{name} visitor: an unknown address says the article was not found and is not indexed", 'Article not found' in await ev("document.getElementById('blog').innerText") and await ev("document.querySelector('meta[name=robots]').content")=='noindex')
      ok(f"{name} visitor: no page errors", not errs, errs[:2]); await ctx.close()
      ctx,pg,errs=await page(b,vp,dsf,'blog/index.html',PUBLIC,dcrole='anon',bad=True); ev=pg.evaluate
      ok(f"{name} visitor: with no posts yet the page says the first articles are on their way", 'first articles are on their way' in await ev("document.getElementById('blog').innerText")); await ctx.close()
      # ================================================================ portal: client
      ctx,pg,errs=await page(b,vp,dsf,'portal.html',PORTAL,dcrole='client'); ev=pg.evaluate
      await ev("()=>{var b=document.querySelector('[data-go=\"community\"]');b&&b.click()}"); await pg.wait_for_timeout(1200)
      t=await ev("()=>{var s=document.querySelector('[data-v=\"community\"]');return s&&!s.hidden?s.innerText:''}")
      ok(f"{name} client: Community lists the topics, pinned first, without the hidden advert", t.find('How long does a website take')>=0 and t.find('How long')<t.find('Facebook or Google') and 'Buy cheap' not in t and 'answered by Lytmoz' in t, t[:400])
      ok(f"{name} client: Community is reached from the portal's More menu", await ev("!!document.querySelector('[data-v=\"more\"] [data-go=\"community\"]')"))
      await pg.click('[data-fp-cat="marketing"]'); await pg.wait_for_timeout(300); t=await ev("document.getElementById('fm-portal').innerText")
      ok(f"{name} client: the category chips filter the list", 'Facebook or Google' in t and 'How long does a website' not in t)
      await pg.click('[data-fp-cat=""]'); await pg.wait_for_timeout(200)
      await pg.screenshot(path=f"{SHOT}/{name}-client-community.png", full_page=False)
      await pg.click('[data-fp-open]'); await pg.wait_for_timeout(900); t=await ev("document.getElementById('fm-portal').innerText")
      ok(f"{name} client: a topic shows names as first name and initial, and marks the team", 'Adwoa P. · partner' in t and 'Lytmoz team · Mana' in t and 'partner@example' not in t, t[:400])
      await pg.click('[data-fp-reply]'); await dialog_submit(pg,{'b':'Thank you, that helps.'})
      call=await ev(LAST,'fm_reply'); ok(f"{name} client: Reply sends the reply", call and call[1].get('body_')=='Thank you, that helps.', call)
      await pg.click('[data-fp-back]'); await pg.wait_for_timeout(600); await pg.click('[data-fp-new]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      ok(f"{name} client: Ask a question asks category, title and text", await ev(FIELDS)==['c','t','b'] and any('Running a business' in o for o in await ev(OPTS,'c')))
      await dialog_submit(pg,{'c':'apps','t':'Can I take bookings online?','b':'For a small spa.'})
      call=await ev(LAST,'fm_topic_add'); ok(f"{name} client: … and posts it", call and call[1].get('category_')=='apps' and call[1].get('title_')=='Can I take bookings online?', call)
      ok(f"{name} client: no page errors or browser pop-ups", not errs, errs[:2]); await ctx.close()
      # ================================================================ portal: the client whose advert was hidden
      ctx,pg,errs=await page(b,vp,dsf,'portal.html',PORTAL,dcrole='client2'); ev=pg.evaluate
      await ev("()=>{var b=document.querySelector('[data-go=\"community\"]');b&&b.click()}"); await pg.wait_for_timeout(1200)
      t=await ev("document.getElementById('fm-portal').innerText")
      ok(f"{name} client2: she sees her own topic marked hidden by Lytmoz", 'Buy cheap followers here' in t and 'hidden by Lytmoz' in t, t[:300])
      await ev("()=>{var b=[...document.querySelectorAll('[data-fp-open]')].find(x=>/Buy cheap/.test(x.textContent));b&&b.click()}"); await pg.wait_for_timeout(900); t=await ev("document.getElementById('fm-portal').innerText")
      ok(f"{name} client2: opening it shows the reason and no Reply button", 'Advertising is not allowed' in t and not await ev("!!document.querySelector('[data-fp-reply]')"), t[:300])
      ok(f"{name} client2: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
