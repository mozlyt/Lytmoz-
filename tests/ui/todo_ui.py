# Browser checks for App 16 To-do (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/todo-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app16'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>(document.getElementById('td-root')||{}).innerText||''"
CALLED="(n)=>__RPC.filter(c=>c[0]===n).map(c=>c[1])"
VISIBLE="(p)=>{var s=document.querySelector('[data-panel=\"'+p+'\"]');return !!s&&!s.hidden}"
async def page(b,vp,dsf,pre="",answers=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]; q=list(answers or [])
  pg.on("pageerror", lambda e: errs.append(str(e)))
  pg.on("dialog", native(errs)); await pg.add_init_script(auto_js(None, q))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf,answers=["Clients to call","Client calls"]); ev=pg.evaluate; who=name+" owner: "
      ok(who+"App 16 opens To-do", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"td\"]')"))
      await ev(GO,"td"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(who+"My day opens first with the date", 'My day' in t and await ev("document.querySelector('[data-td-view=day]').getAttribute('aria-selected')")=='true')
      ok(who+"today's to-dos, overdue first", 'My to-dos (3)' in t and t.find('Renew domain') < t.find('Call the printer') and 'Overdue' in t)
      ok(who+"today's meetings and site jobs from Apps 13 and 14", "Today's schedule (2)" in t and 'Quote meeting' in t and 'Install POS' in t and '10:00' in t)
      ok(who+"assigned work due and work to review", 'Assigned work (2)' in t and 'Send invoice to Acme' in t and 'Logo options' in t and 'To review' in t)
      ok(who+"open support tickets from App 15", 'My support tickets (1)' in t and 'Checkout error' in t)
      await pg.screenshot(path=f"{SHOTS}/app16-owner-{name}-my-day.png", full_page=False)
      await pg.click("#td-add button[type=submit]"); await pg.wait_for_timeout(200)
      ok(who+"an empty to-do is stopped", 'Write the to-do first' in await ev(TXT) and not await ev(CALLED,'td_save'))
      await pg.fill("#td-add [name=title]","Send Kofi the brief"); await pg.click("#td-add button[type=submit]"); await pg.wait_for_timeout(600)
      c=(await ev(CALLED,'td_save'))[-1]
      ok(who+"quick add from My day is due today", c['title_']=='Send Kofi the brief' and c['due_'] and c['repeat_']=='none' and 'Send Kofi the brief' in await ev(TXT), str(c))
      await pg.click("[data-td-tick='12']"); await pg.wait_for_timeout(700)
      ok(who+"ticking a to-do marks it done", (await ev(CALLED,'td_done'))[-1]=={'tid':12,'done_':True} and 'Call the printer' not in await ev(TXT))
      await pg.click("[data-td-tick='13']"); await pg.wait_for_timeout(300)
      ok(who+"ticking a repeating to-do says the next one is coming", 'next one is on your list' in await ev(TXT))
      await pg.wait_for_timeout(1200)
      await pg.click("[data-td-view='upcoming']"); await pg.wait_for_timeout(600); t=await ev(TXT)
      ok(who+"Upcoming shows later to-dos, including tomorrow's repeat", 'Plan Q1 offers' in t and 'Check the inbox' in t and 'Tomorrow' in t and 'Every day' in t)
      await pg.click("[data-td-view='all']"); await pg.wait_for_timeout(600)
      await pg.click("[data-td-star='14']"); await pg.wait_for_timeout(600)
      ok(who+"the star toggles", (await ev(CALLED,'td_save'))[-1]['starred_']==True and await ev("document.querySelector('[data-td-star=\"14\"]').getAttribute('aria-pressed')")=='true')
      await pg.click("[data-td-edit='14']"); await pg.wait_for_timeout(300)
      await pg.fill("#td-edit [name=title]","Plan Q1 offers with Ama"); await pg.fill("#td-edit [name=notes]","Bring last year's numbers"); await pg.fill("#td-edit [name=due]","")
      await pg.select_option("#td-edit [name=rep]","weekly"); await pg.click("#td-edit button[type=submit]"); await pg.wait_for_timeout(300)
      ok(who+"a repeat without a due date is stopped", 'needs a due date' in await ev(TXT))
      await pg.select_option("#td-edit [name=rep]","none"); await pg.select_option("#td-edit [name=list]","1"); await pg.click("#td-edit button[type=submit]"); await pg.wait_for_timeout(600)
      c=(await ev(CALLED,'td_save'))[-1]
      ok(who+"editing saves title, notes, list and clears the date", c['tid']==14 and c['notes_']=="Bring last year's numbers" and c['list_']==1 and c['due_'] is None and 'Plan Q1 offers with Ama' in await ev(TXT))
      await pg.click("[data-td-list='1']"); await pg.wait_for_timeout(600); t=await ev(TXT)
      ok(who+"a list shows its to-dos", 'Errands' in t and 'Buy printer ink' in t and 'Plan Q1 offers with Ama' in t)
      await pg.click("[data-td-newlist]"); await pg.wait_for_timeout(700)
      ok(who+"a new list opens empty", (await ev(CALLED,'td_list_save'))[-1]=={'lid':None,'name_':'Clients to call'} and 'This list is empty.' in await ev(TXT))
      await pg.click("[data-td-more]"); await pg.wait_for_timeout(200)
      await pg.fill("#td-add [name=title]","Ring Gold Coast Tours"); await pg.click("#td-add button[type=submit]"); await pg.wait_for_timeout(600)
      ok(who+"adding inside a list puts it on that list", (await ev(CALLED,'td_save'))[-1]['list_']==11 and 'Ring Gold Coast Tours' in await ev(TXT))
      await pg.click("[data-td-rename]"); await pg.wait_for_timeout(600)
      ok(who+"renaming a list", 'Client calls' in await ev(TXT))
      await pg.click("[data-td-dellist]"); await pg.wait_for_timeout(700)
      ok(who+"deleting a list keeps its to-dos in the main list", (await ev(CALLED,'td_list_delete'))[-1]=={'lid':11} and 'Ring Gold Coast Tours' in await ev(TXT))
      await pg.click("[data-td-edit='15']"); await pg.wait_for_timeout(300); await pg.click("[data-td-del='15']"); await pg.wait_for_timeout(600)
      ok(who+"deleting a to-do", (await ev(CALLED,'td_delete'))[-1]=={'tid':15} and 'Buy printer ink' not in await ev(TXT))
      await pg.click("[data-td-view='done']"); await pg.wait_for_timeout(600); t=await ev(TXT)
      ok(who+"Done lists finished to-dos without an add box", 'Pay the electricity bill' in t and 'Call the printer' in t and not await ev("!!document.querySelector('#td-add')"))
      await pg.screenshot(path=f"{SHOTS}/app16-owner-{name}-done.png", full_page=False)
      ok(who+"no page errors while using To-do", not errs, errs[:2]); n_before=len(errs)
      await pg.click("[data-td-view='day']"); await pg.wait_for_timeout(700)
      await pg.click("[data-td-jump='ap']"); await pg.wait_for_timeout(700)
      ok(who+"a meeting in My day opens Appointments", await ev(VISIBLE,'ap'))
      await ev(GO,"td"); await pg.wait_for_timeout(800); await pg.click("[data-td-jump='work']"); await pg.wait_for_timeout(700)
      ok(who+"assigned work opens Staff tasks", await ev(VISIBLE,'company'))
      ok(who+"page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      await ctx.close()  # errors after jumping come from the other apps' screens, which have no test data here
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';"); ev=pg.evaluate
    ok("staff: one HQ menu with a My day & to-dos entry", await ev("document.querySelectorAll('.hq-nav').length")==1 and await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.td-staff');return !!b&&getComputedStyle(b).display!=='none'})()"))
    ok("staff: each menu button appears once", await ev("(()=>{var s=[].map.call(document.querySelectorAll('.hq-nav .nav-i'),b=>b.outerHTML);return s.length===new Set(s).size})()"))
    await pg.click(".hq-nav .nav-i.td-staff"); await pg.wait_for_timeout(900); t=await ev(TXT)
    ok("staff: My day shows", 'My to-dos' in t and 'Quote meeting' in t)
    await pg.screenshot(path=f"{SHOTS}/app16-staff-phone-my-day.png", full_page=False)
    ok("staff: no page errors while using To-do", not errs, errs[:2])
    await pg.click("[data-td-jump='hd']"); await pg.wait_for_timeout(800)
    ok("staff: a ticket in My day opens Helpdesk", await ev(VISIBLE,'hd') and (await ev(CALLED,'hd_get') or [{}])[-1].get('tid')==21)
    await pg.click(".hq-nav .nav-i.td-staff"); await pg.wait_for_timeout(900); await pg.click("[data-td-jump='fs']"); await pg.wait_for_timeout(800)
    ok("staff: a site job in My day opens Field Service", await ev(VISIBLE,'fs') and (await ev(CALLED,'fs_get') or [{}])[-1].get('jid')==1)
    await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__TDERR=true;"); ev=pg.evaluate
    await ev(GO,"td"); await pg.wait_for_timeout(800)
    ok("before the database update: explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-td-retry]')"))
    await ctx.close(); await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:110])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
