# Browser checks for App 17 Approvals (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/approvals-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app17'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>(document.getElementById('av-root')||{}).innerText||''"
CALLED="(n)=>__RPC.filter(c=>c[0]===n).map(c=>c[1])"
VISIBLE="(p)=>{var s=document.querySelector('[data-panel=\"'+p+'\"]');return !!s&&!s.hidden}"
async def page(b,vp,dsf,pre=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs)); await pg.add_init_script(auto_js('Delivery came early'))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate; who=name+" owner: "
      ok(who+"App 17 opens Approvals", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"av\"]')"))
      await ev(GO,"av"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(who+"one inbox of everything waiting across HQ", 'Waiting for me (8)' in t and 'Work from home Friday' in t and all(x in t for x in ['Camera kit','Annual leave','Timesheet, week of','Unreviewed copy','Payment MOMO-123','Invite Esi Owusu','Prototype: Bakery landing page']))
      ok(who+"approvals show the step, the role and the amount", 'step 3 of 3 · you decide as The owner' in t and 'GHS 15,000' in t and 'GHS 2,500' in t)
      ok(who+"the owner has no New request tab", 'New request' not in t)
      await pg.screenshot(path=f"{SHOTS}/app17-owner-{name}-inbox.png", full_page=False)
      await pg.click("[data-av-item='approval'][data-av-id='41']"); await pg.wait_for_timeout(600); t=await ev(TXT)
      ok(who+"a request shows details, link and every step with who decided", 'For client shoots' in t and 'Open the attached link' in t and 'Kofi Boateng' in t and 'Efua Asante' in t and '"Needed"' in t and 'Waiting' in t)
      await pg.click("#av-decide button[data-approve='0']"); await pg.wait_for_timeout(200)
      ok(who+"rejecting needs a reason", 'Say why you are rejecting it' in await ev(TXT) and not await ev(CALLED,'apv_decide'))
      await pg.screenshot(path=f"{SHOTS}/app17-owner-{name}-request.png", full_page=False)
      await pg.click("#av-decide button[data-approve='1']"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(who+"approving the last step approves the request", (await ev(CALLED,'apv_decide'))[-1]=={'aid':41,'approve_':True,'note_':None} and 'Approved' in t and not await ev("!!document.querySelector('#av-decide')"))
      await pg.click("[data-av-back]"); await pg.wait_for_timeout(700)
      ok(who+"it leaves the inbox", 'Waiting for me (7)' in await ev(TXT) and 'Camera kit' not in await ev(TXT))
      await pg.click("[data-av-tab='history']"); await pg.wait_for_timeout(600)
      ok(who+"My decisions lists it", 'Camera kit' in await ev(TXT) and 'You approved' in await ev(TXT))
      await pg.click("[data-av-tab='routing']"); await pg.wait_for_timeout(600); t=await ev(TXT)
      ok(who+"routing shows who decides each kind", 'From GHS 1,000: Department head → Finance' in t and 'From GHS 10,000: Department head → Finance → The owner' in t)
      await pg.click("[data-av-edit='purchase']"); await pg.wait_for_timeout(300)
      await pg.click("[data-av-delrow] >> nth=2"); await pg.click("[data-av-delrow] >> nth=1")
      await pg.click("[data-av-addrow]"); await pg.fill("[data-av-row] >> nth=1 >> [name=min]","5000")
      await pg.select_option("[data-av-row] >> nth=1 >> [name=step] >> nth=0","dept_head"); await pg.select_option("[data-av-row] >> nth=1 >> [name=step] >> nth=1","owner")
      await pg.click("#av-routing button[type=submit]"); await pg.wait_for_timeout(700)
      c=(await ev(CALLED,'apv_policy_save'))[-1]
      ok(who+"the owner changes purchase routing", c['kind_']=='purchase' and c['rows_']==[{'min_amount_cents':0,'steps':['dept_head']},{'min_amount_cents':500000,'steps':['dept_head','owner']}] and 'From GHS 5,000: Department head → The owner' in await ev(TXT), str(c))
      await pg.click("[data-av-tab='inbox']"); await pg.wait_for_timeout(600)
      await pg.click("[data-av-item='leave']"); await pg.wait_for_timeout(700)
      ok(who+"leave opens Time Off", await ev(VISIBLE,'timeoff'))
      await ev(GO,"av"); await pg.wait_for_timeout(800); await pg.click("[data-av-item='work']"); await pg.wait_for_timeout(700)
      ok(who+"work opens Staff tasks", await ev(VISIBLE,'company'))
      await ev(GO,"av"); await pg.wait_for_timeout(800); await pg.click("[data-av-item='payment']"); await pg.wait_for_timeout(700)
      ok(who+"a client payment opens Payments", await ev(VISIBLE,'payments'))
      ok(who+"page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      await ctx.close()
    # staff member who sends requests
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';"); ev=pg.evaluate
    ok("staff: one HQ menu with an Approvals entry", await ev("document.querySelectorAll('.hq-nav').length")==1 and await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.av-staff');return !!b&&getComputedStyle(b).display!=='none'})()"))
    ok("staff: each menu button appears once", await ev("(()=>{var s=[].map.call(document.querySelectorAll('.hq-nav .nav-i'),b=>b.outerHTML);return s.length===new Set(s).size})()"))
    await pg.click(".hq-nav .nav-i.av-staff"); await pg.wait_for_timeout(900); t=await ev(TXT)
    ok("staff: nothing waiting, and a New request tab", 'Nothing is waiting for your decision' in t and 'New request' in t)
    await pg.click("[data-av-tab='new']"); await pg.wait_for_timeout(600)
    await pg.fill("#av-new [name=title]","Laptop repair"); await pg.fill("#av-new [name=details]","Screen is cracked"); await pg.click("#av-new button[type=submit]"); await pg.wait_for_timeout(200)
    ok("staff: a purchase needs an amount", 'Give the amount for a purchase' in await ev(TXT) and not await ev(CALLED,'apv_request'))
    await pg.fill("#av-new [name=amount]","500"); await pg.wait_for_timeout(100)
    r1=await ev("document.getElementById('av-route').textContent")
    await pg.fill("#av-new [name=amount]","2500"); await pg.wait_for_timeout(100)
    r2=await ev("document.getElementById('av-route').textContent")
    ok("staff: the form shows who will decide as the amount changes", r1=='It will go to: Department head.' and r2=='It will go to: Department head → Finance.', r1+' / '+r2)
    await pg.fill("#av-new [name=link]","not a link"); await pg.click("#av-new button[type=submit]"); await pg.wait_for_timeout(200)
    ok("staff: a bad link is stopped", 'must start with http' in await ev(TXT))
    await pg.fill("#av-new [name=link]","https://example.com/quote.pdf")
    await pg.screenshot(path=f"{SHOTS}/app17-staff-phone-new-request.png", full_page=False)
    await pg.click("#av-new button[type=submit]"); await pg.wait_for_timeout(800); t=await ev(TXT)
    c=(await ev(CALLED,'apv_request'))[-1]
    ok("staff: sending opens the request, waiting on the head", c=={'kind_':'purchase','title_':'Laptop repair','details_':'Screen is cracked','amount_cents_':250000,'currency_':'GHS','needed_by_':None,'link_':'https://example.com/quote.pdf'} and 'Waiting' in t and 'Finance' in t and 'Withdraw request' in t, str(c))
    await pg.click("[data-av-withdraw]"); await pg.wait_for_timeout(700)
    ok("staff: withdrawing it", (await ev(CALLED,'apv_withdraw'))[-1]['why_']=='Delivery came early' and 'Withdrawn' in await ev(TXT))
    await pg.click("[data-av-back]"); await pg.wait_for_timeout(500); await pg.click("[data-av-tab='mine']"); await pg.wait_for_timeout(600); t=await ev(TXT)
    ok("staff: My requests shows each one's progress", 'Laptop repair' in t and 'Camera kit' in t and '2 of 3 approved' in t and 'waiting on The owner' in t and 'Rejected' in t and 'Withdrawn' in t)
    await pg.screenshot(path=f"{SHOTS}/app17-staff-phone-my-requests.png", full_page=False)
    await pg.click("[data-av-open='43']"); await pg.wait_for_timeout(600)
    ok("staff: the rejection reason is shown", 'Clause 4 needs legal review' in await ev(TXT))
    await pg.click("[data-av-back]"); await pg.wait_for_timeout(500); await pg.click("[data-av-tab='routing']"); await pg.wait_for_timeout(500)
    ok("staff: can read routing but not change it", 'Department head' in await ev(TXT) and not await ev("!!document.querySelector('[data-av-edit]')"))
    ok("staff: no page errors", not errs, errs[:2]); await ctx.close()
    # department head who decides
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';window.__AVHEAD=true;"); ev=pg.evaluate
    await pg.click(".hq-nav .nav-i.av-staff"); await pg.wait_for_timeout(900); t=await ev(TXT)
    ok("head: sees the request waiting on them", 'Work from home Friday' in t and 'you decide as Department head' in t and 'Camera kit' not in t)
    await pg.click("[data-av-item='approval'][data-av-id='42']"); await pg.wait_for_timeout(600)
    await pg.fill("#av-decide [name=note]","Please come in; client visit on Friday"); await pg.click("#av-decide button[data-approve='0']"); await pg.wait_for_timeout(700)
    ok("head: rejects with a reason", (await ev(CALLED,'apv_decide'))[-1]=={'aid':42,'approve_':False,'note_':'Please come in; client visit on Friday'} and 'Rejected' in await ev(TXT))
    ok("head: no page errors", not errs, errs[:2]); await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';window.__AVHEAD=true;window.__AVDENY=true;"); ev=pg.evaluate
    await pg.click(".hq-nav .nav-i.av-staff"); await pg.wait_for_timeout(900); await pg.click("[data-av-item='approval'][data-av-id='42']"); await pg.wait_for_timeout(600)
    await pg.click("#av-decide button[data-approve='1']"); await pg.wait_for_timeout(600)
    ok("head: the engine's refusal is shown on the form", 'another person must decide this one' in await ev(TXT))
    await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__AVERR=true;"); ev=pg.evaluate
    await ev(GO,"av"); await pg.wait_for_timeout(800)
    ok("before the database update: explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-av-retry]')"))
    await ctx.close(); await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:120])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
