# Browser checks for App 22 Website Builder (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/websites-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app22'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>(document.getElementById('wb-root')||{}).innerText||''"
CALLED="(n)=>__RPC.filter(c=>c[0]===n).map(c=>c[1])"
FN="(n)=>__FN.filter(c=>c[0]===n).map(c=>c[1])"
VISIBLE="(p)=>{var s=document.querySelector('[data-panel=\"'+p+'\"]');return !!s&&!s.hidden}"
DIALOG={'v':None}
async def page(b,vp,dsf,pre=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e)))
  pg.on("dialog", native(errs)); await pg.add_init_script(auto_js(None))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate; who=name+" owner: "
      ok(who+"App 22 opens Website Builder", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"wb\"]')"))
      ok(who+"the existing Websites & apps and Website editing stay in App 22", await ev("!!document.querySelector('#side-nav .dm-s[data-go=\"sites\"]')") and await ev("!!document.querySelector('#side-nav .dm-s[data-go=\"set:web\"]')"))
      await ev(GO,"wb"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(who+"the list shows made and connected sites with their state", 'Ama Bakes' in t and 'Answering questions' in t and 'Kofi Tours' in t and 'Waiting for verification' in t and 'Esi Catering' in t and 'Connected · esicatering.com' in t and '3 pages' in t)
      await pg.screenshot(path=f"{SHOTS}/app22-owner-{name}-list.png", full_page=False)
      # ---- create flow ----
      await pg.click("[data-wb-open='1']"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(who+"a new website shows the six steps", all(x in t for x in ['1. Questions','2. Plan','3. Prototype','4. Checks','5. Approval','6. Live']))
      await pg.click("#wb-plan button[type=submit]"); await pg.wait_for_timeout(500)
      ok(who+"the plan needs the required answers", 'Answer these first: What does the business do?' in await ev(TXT))
      await pg.fill("#wb-answers [name=business_about]","Fresh bread and cakes baked daily in Madina.")
      await pg.check("#wb-answers input[name=purpose][value='Bring in enquiries']")
      await pg.fill("#wb-answers [name=audience]","Families and offices nearby")
      for pgname in ['Home','Products','Contact']: await pg.check(f"#wb-answers input[name=pages][value='{pgname}']")
      await pg.check("#wb-answers input[name=features][value='WhatsApp button']")
      await pg.select_option("#wb-answers [name=style]","Warm and friendly"); await pg.select_option("#wb-answers [name=content_ready]","Some of it")
      await pg.fill("#wb-answers [name=contact]","WhatsApp 024 000 0001")
      await pg.screenshot(path=f"{SHOTS}/app22-owner-{name}-questions.png", full_page=False)
      await pg.click("#wb-answers button[type=submit]"); await pg.wait_for_timeout(700)
      a=(await ev(CALLED,'pf_answers_save'))[-1]['a']
      ok(who+"answers are saved with ticked options as lists", a['pages']==['Home','Products','Contact'] and a['purpose']==['Bring in enquiries'] and a['style']=='Warm and friendly' and a['location']=='' and 'Answers saved' in await ev(TXT), str(a)[:200])
      await pg.fill("#wb-plan [name=notes]","Bakery photos to follow"); await pg.click("#wb-plan button[type=submit]"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(who+"the plan shows pages, features, look and the AI brief", 'Version 1' in t and 'Home · Products · Contact' in t and 'WhatsApp button' in t and 'Warm and friendly' in t and 'The brief the AI receives' in t)
      await pg.click("[data-wb-generate]"); await pg.wait_for_timeout(900)
      g=(await ev(FN,'ai-build'))[-1]; l=(await ev(CALLED,'pf_link_build'))[-1]
      ok(who+"generating sends the plan to the AI and links the prototype", g['action']=='generate' and g['title']=='Ama Bakes' and g['brief'].startswith('Website for Ama Bakes') and g['project_id']==9 and l=={'pid':1,'build_id_':501}, str(g)[:150])
      ok(who+"the prototype shows as being made", 'Being made' in await ev(TXT))
      await pg.wait_for_timeout(13000); t=await ev(TXT)
      ok(who+"the screen updates when the prototype is ready", '#501' in t and 'Ready' in t and 'Run the checks' in t, t[-300:])
      await pg.click("[data-wb-check='501']"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(who+"checks list what to fix", 'Checks: 1 to fix' in t and 'Facts confirmed' in t and 'placeholders still need' in t)
      await pg.evaluate("v=>__LZQ.push(v)", 'Approved on WhatsApp today'); await pg.click("[data-wb-approve='501']"); await pg.wait_for_timeout(700)
      ok(who+"approval is recorded with how it was given", (await ev(CALLED,'pf_approve'))[-1]=={'pid':1,'build_id_':501,'how_':'Approved on WhatsApp today'} and 'Approved by client' in await ev(TXT))
      await pg.click("[data-wb-publish]"); await pg.wait_for_timeout(700)
      ok(who+"a prototype that failed its checks is not published", 'failed 1 check' in await ev(TXT))
      await pg.evaluate("v=>__LZQ.push(v)", 'Remove the placeholders; opening hours are 6am to 8pm'); await pg.click("[data-wb-revise='501']"); await pg.wait_for_timeout(900)
      g=(await ev(FN,'ai-build'))[-1]
      ok(who+"asking the AI for changes revises that prototype", g=={'action':'revise','build_id':501,'instruction':'Remove the placeholders; opening hours are 6am to 8pm'}, str(g))
      await ev("()=>{var p=__WB.P[0];p.builds.forEach(b=>{b.status='ready';if(b.id===502)b.resp='accepted';})}")
      await pg.click("[data-wb-back]"); await pg.wait_for_timeout(500); await pg.click("[data-wb-open='1']"); await pg.wait_for_timeout(700)
      await pg.click("[data-wb-check='502']"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(who+"the revision passes and shows the client said yes", 'Checks: passed' in t and 'Client said yes' in t and 'Use the approved one' in t)
      await pg.click("[data-wb-approve='502']"); await pg.wait_for_timeout(700)
      ok(who+"using the client's own approval needs no note", (await ev(CALLED,'pf_approve'))[-1]=={'pid':1,'build_id_':502,'how_':None})
      await pg.click("[data-wb-publish]"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(who+"publishing gives the site its own link", 'Published at https://lytmoz.com/site/?p=ama-bakes' in t and 'lytmoz.com/site/?p=ama-bakes' in t and 'Live' in t)
      await pg.screenshot(path=f"{SHOTS}/app22-owner-{name}-published.png", full_page=False)
      await pg.evaluate("v=>__LZQ.push(v)", 'Client renovating'); await pg.click("[data-wb-state='pause']"); await pg.wait_for_timeout(700)
      ok(who+"pausing asks for a reason", (await ev(CALLED,'pf_set_state'))[-1]=={'pid':1,'action_':'pause','why_':'Client renovating'} and 'Paused' in await ev(TXT))
      await ev("()=>{window.__WBPREVIEW=true}")
      async with ctx.expect_page() as np: await pg.click("[data-wb-preview='502']")
      pv=await np.value; await pv.wait_for_timeout(600)
      ok(who+"preview opens in a sealed frame", await pv.evaluate("(()=>{var f=document.querySelector('iframe');return !!f&&f.getAttribute('sandbox')==='allow-scripts'&&f.srcdoc.indexOf('Ama Bakes')>0})()"))
      await pv.close()
      await pg.click("[data-wb-studio='502']"); await pg.wait_for_timeout(700)
      ok(who+"sending to the client opens that prototype in AI Studio", await ev(VISIBLE,'studio'))
      # ---- connect flow ----
      await ev(GO,"wb"); await pg.wait_for_timeout(800); await pg.click("[data-wb-new='connect']"); await pg.wait_for_timeout(700)
      await pg.fill("#wb-new [name=name]","Ama Catering"); await pg.fill("#wb-new [name=url]","nonsense"); await pg.click("#wb-new button[type=submit]"); await pg.wait_for_timeout(500)
      ok(who+"a wrong address is explained", 'does not look right' in await ev(TXT))
      await pg.fill("#wb-new [name=url]","amacatering.com"); await pg.select_option("#wb-new [name=project]","9"); await pg.click("#wb-new button[type=submit]"); await pg.wait_for_timeout(800)
      ok(who+"connecting: choosing the project fills in its client", await ev("__CREATED")=={'kind':'website','mode':'connect','name':'Ama Catering','client_id':'c1','project_id':'9','url':'amacatering.com'}, str(await ev("__CREATED")))
      t=await ev(TXT)
      ok(who+"the verification line to give the client", '<meta name="lytmoz-site-verification" content="lytmoz-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa">' in t and 'Send on WhatsApp' in t and 'Nothing else on their site changes' in t)
      await pg.screenshot(path=f"{SHOTS}/app22-owner-{name}-verify.png", full_page=False)
      await ev(GO,"wb:2"); await pg.wait_for_timeout(800); await pg.click("[data-wb-scan]"); await pg.wait_for_timeout(1000); t=await ev(TXT)
      ok(who+"Check now verifies and lists the pages", (await ev(FN,'platform-connect'))[-1]=={'action':'check','platform_id':2} and 'Connected. 2 pages found.' in t and '2 found in its sitemap' in t and 'Custom-built' in t, t[:300])
      await ev(GO,"wb:3"); await pg.wait_for_timeout(800); t=await ev(TXT)
      ok(who+"a WordPress site shows its blog for Blog and its shop for eCommerce", 'WordPress' in t and 'blog that the Blog app can connect to' in t and 'WooCommerce catalogue that eCommerce can bring' in t and 'Lytmoz does not change it' in t)
      await pg.screenshot(path=f"{SHOTS}/app22-owner-{name}-connected.png", full_page=False)
      ok(who+"page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(who+"no page errors", not errs, errs[:2])
      await ctx.close()
    # staff web builder
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';"); ev=pg.evaluate
    await pg.wait_for_timeout(500)
    ok("staff: one HQ menu with a Websites entry", await ev("document.querySelectorAll('.hq-nav').length")==1 and await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.wb-staff');return !!b&&!b.hidden&&getComputedStyle(b).display!=='none'})()"))
    ok("staff: each menu button appears once", await ev("(()=>{var s=[].map.call(document.querySelectorAll('.hq-nav .nav-i'),b=>b.outerHTML);return s.length===new Set(s).size})()"))
    await pg.click(".hq-nav .nav-i.wb-staff"); await pg.wait_for_timeout(900)
    ok("staff: the builder opens", 'Ama Bakes' in await ev(TXT) and 'New website' in await ev(TXT))
    await pg.click("[data-wb-new='create']"); await pg.wait_for_timeout(700); await pg.fill("#wb-new [name=name]","Esi Beauty"); await pg.click("#wb-new button[type=submit]"); await pg.wait_for_timeout(800)
    ok("staff: starts a new website", (await ev("__CREATED"))['name']=='Esi Beauty' and '1. Questions' in await ev(TXT))
    await pg.screenshot(path=f"{SHOTS}/app22-staff-phone-new.png", full_page=False)
    ok("staff: no page errors", not errs, errs[:2]); await ctx.close()
    # viewer (client access only)
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';window.__WBVIEW=true;"); ev=pg.evaluate
    await pg.click(".hq-nav .nav-i.wb-staff"); await pg.wait_for_timeout(900)
    ok("viewer: sees the list but cannot start one", 'Esi Catering' in await ev(TXT) and 'New website' not in await ev(TXT))
    await pg.click("[data-wb-open='2']"); await pg.wait_for_timeout(700); t=await ev(TXT)
    ok("viewer: no verification token, no Check now, no state buttons", 'lytmoz-site-verification' not in t and not await ev("!!document.querySelector('[data-wb-scan],[data-wb-state]')"))
    ok("viewer: no page errors", not errs, errs[:2]); await ctx.close()
    # no AI connected yet
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__NOAI=true;"); ev=pg.evaluate
    await ev(GO,"wb:1"); await pg.wait_for_timeout(800)
    await ev("()=>{var p=__WB.P[0];p.spec={version:1,by:'x',created_at:new Date().toISOString(),brief:'Website for Ama Bakes. A bakery.',spec:{pages:[{name:'Home'}],features:[],style:{look:'Warm'}}};p.status='spec_ready'}")
    await ev(GO,"wb:1"); await pg.wait_for_timeout(800); await pg.click("[data-wb-generate]"); await pg.wait_for_timeout(800)
    ok("no AI key yet: says what to do", 'Claude is not connected. The owner connects it in AI & Integrations.' in await ev(TXT) and not await ev(CALLED,'pf_link_build'))
    await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__WBERR=true;"); ev=pg.evaluate
    await ev(GO,"wb"); await pg.wait_for_timeout(800)
    ok("before the database update: explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-wb-retry]')"))
    await ctx.close()
    # public page
    ctx=await b.new_context(viewport={"width":412,"height":915}); pg=await ctx.new_page(); perr=[]; pg.on("pageerror", lambda e: perr.append(str(e)))
    STUB="(function(){window.supabase={createClient:function(){return {rpc:function(n,a){window.__PUB=[n,a];return Promise.resolve({data:a.slug_==='ama-bakes'?{name:'Ama Bakes',html:'<!DOCTYPE html><html><body><h1>Ama Bakes</h1></body></html>'}:null,error:null})}}}}})();"
    await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=STUB, content_type="application/javascript"))
    await pg.goto("http://localhost:8765/site/?p=AMA-BAKES"); await pg.wait_for_timeout(1500)
    ok("public: the published site opens by its link", await pg.title()=='Ama Bakes' and await pg.evaluate("window.__PUB[1].slug_")=='ama-bakes')
    ok("public: it runs sealed off from Lytmoz (no same-origin)", await pg.evaluate("(()=>{var f=document.querySelector('iframe');var s=f.getAttribute('sandbox');return s.indexOf('allow-scripts')>=0&&s.indexOf('allow-same-origin')<0&&f.srcdoc.indexOf('Ama Bakes')>0})()"))
    await pg.screenshot(path=f"{SHOTS}/app22-public-phone.png", full_page=False)
    await pg.goto("http://localhost:8765/site/?p=missing-site"); await pg.wait_for_timeout(1200)
    ok("public: a missing or paused site says so", 'This website is not available' in await pg.inner_text('body'))
    await pg.goto("http://localhost:8765/site/?p=%3Cscript%3E"); await pg.wait_for_timeout(800)
    ok("public: a bad link name is refused without asking the database", 'not available' in await pg.inner_text('body'))
    ok("public: no page errors", not perr, perr[:2]); await ctx.close()
    await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:160])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
