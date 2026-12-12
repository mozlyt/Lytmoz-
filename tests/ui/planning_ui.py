# Browser checks for App 12 Planning (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, json, os, datetime
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/planning-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app12'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>(document.getElementById('pl-root')||{}).innerText||''"
TODAY=datetime.date.today().isoformat()
async def page(b,vp,dsf,pre=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs)); await pg.add_init_script(auto_js(None))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      ok(name+" owner: App 12 is no longer Planned", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"pl\"]')") and not await ev("!!document.querySelector('[data-dm-planned=\"12\"]')"))
      await ev(GO,"pl"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" owner: board shows each person, week totals and capacity", 'Ama Mensah' in t and 'Kofi Boateng' in t and '9h of 40h' in t and '6h a day' in t, t[:120].replace('\n',' | '))
      ok(name+" owner: an over-booked day is flagged", 'over' in t)
      ok(name+" owner: unplanned open tasks are listed, overdue marked", 'Open tasks not planned yet' in t and 'Order form · overdue' in t)
      await pg.screenshot(path=f"{SHOTS}/app12-owner-{name}-board.png", full_page=False)
      await pg.click("[data-pl-task='12']"); await pg.wait_for_timeout(300)
      ok(name+" owner: clicking an unplanned task opens the form with it chosen", await ev("document.querySelector('#pl-form [name=task]').value")=='12' and await ev("document.querySelector('#pl-form [name=who]').value")=='s1')
      ok(name+" owner: title field hidden for a task", await ev("document.querySelector('#pl-form [data-pl-for=title]').hidden"))
      await pg.fill("#pl-form [name=hours]","0.1"); await pg.click("#pl-form button[type=submit]"); await pg.wait_for_timeout(200)
      ok(name+" owner: under 15 minutes is stopped before saving", 'between 0.25 and 16' in await ev(TXT) and not await ev("__RPC.some(c=>c[0]==='pl_save')"))
      await pg.fill("#pl-form [name=hours]","3"); await pg.fill("#pl-form [name=day]",TODAY); await pg.click("#pl-form button[type=submit]"); await pg.wait_for_timeout(700)
      c=await ev("__RPC.filter(c=>c[0]==='pl_save').map(c=>c[1])")
      ok(name+" owner: Plan it sends pl_save with the task and minutes", c and c[-1]['task']==12 and c[-1]['minutes_']==180 and c[-1]['kind_']=='task' and c[-1]['person']=='s1', json.dumps(c[-1:])[:110])
      ok(name+" owner: the task is no longer in the unplanned list", 'Order form · overdue' not in await ev(TXT))
      await pg.click("[data-pl-new]"); await pg.wait_for_timeout(200); await pg.select_option("#pl-form [name=who]","s2"); await pg.wait_for_timeout(200)
      await pg.select_option("#pl-form [name=kind]","meeting")
      ok(name+" owner: choosing Meeting shows the title instead of the task", not await ev("document.querySelector('#pl-form [data-pl-for=title]').hidden") and await ev("document.querySelector('#pl-form [data-pl-for=task]').hidden"))
      await pg.fill("#pl-form [name=hours]","1"); await pg.click("#pl-form button[type=submit]"); await pg.wait_for_timeout(200)
      ok(name+" owner: a meeting needs a title", 'Give it a title' in await ev(TXT))
      await pg.fill("#pl-form [name=title]","Sprint review"); await pg.click("#pl-form button[type=submit]"); await pg.wait_for_timeout(700)
      c=await ev("__RPC.filter(c=>c[0]==='pl_save').map(c=>c[1])")
      ok(name+" owner: meeting saved for the chosen person with no task", c[-1]['person']=='s2' and c[-1]['task'] is None and c[-1]['title_']=='Sprint review', json.dumps(c[-1:])[:110])
      await pg.click("[data-pl-edit='2']"); await pg.wait_for_timeout(300)
      ok(name+" owner: clicking a block opens it for editing", await ev("document.querySelector('#pl-form [name=title]').value")=='Client call' and await ev("document.querySelector('#pl-form [name=who]').disabled"))
      await pg.click("[data-pl-del='2']"); await pg.wait_for_timeout(700)
      ok(name+" owner: Remove deletes the block", await ev("__RPC.some(c=>c[0]==='pl_delete'&&c[1].pid===2)") and 'Client call' not in await ev(TXT))
      await ev("window.__SAVEERR=true"); await pg.click("[data-pl-new]"); await pg.wait_for_timeout(200); await pg.select_option("#pl-form [name=kind]","other")
      await pg.fill("#pl-form [name=title]","Extra"); await pg.fill("#pl-form [name=hours]","8"); await pg.click("#pl-form button[type=submit]"); await pg.wait_for_timeout(500)
      ok(name+" owner: a database refusal is shown on the form", 'more than 16 hours' in await ev(TXT)); await ev("window.__SAVEERR=false"); await pg.click("[data-pl-x]")
      await pg.click("[data-pl-cap='s2']"); await pg.wait_for_timeout(200); await pg.fill("#pl-cap [name=h]","7"); await pg.check("#pl-cap [name=d][value='5']"); await pg.click("#pl-cap button[type=submit]"); await pg.wait_for_timeout(700)
      c=await ev("__RPC.filter(c=>c[0]==='pl_set_capacity').map(c=>c[1])")
      ok(name+" owner: capacity change sends minutes and days", c and c[-1]['daily_minutes_']==420 and sorted(c[-1]['work_days_'])==[1,2,3,4,5] and '7h a day' in await ev(TXT), json.dumps(c[-1:]))
      await pg.click("[data-pl-week='7']"); await pg.wait_for_timeout(700)
      ok(name+" owner: next week loads with a This week button", 'This week' in await ev(TXT))
      ok(name+" owner: page fits the screen width (days scroll inside the card)", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(name+" owner: no page errors", not errs, errs[:2]); await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';"); ev=pg.evaluate
    ok("staff: Planning entry in the workspace menu", await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.pl-staff');return !!b&&getComputedStyle(b).display!=='none'})()"))
    await pg.click(".hq-nav .nav-i.pl-staff"); await pg.wait_for_timeout(800); t=await ev(TXT)
    ok("staff: sees only their own plan, no capacity button", 'Ama Mensah' in t and 'Kofi Boateng' not in t and not await ev("!!document.querySelector('[data-pl-cap]')"))
    await pg.click("[data-pl-new]"); await pg.wait_for_timeout(200); await pg.select_option("#pl-form [name=kind]","leave"); await pg.fill("#pl-form [name=title]","Doctor"); await pg.fill("#pl-form [name=hours]","2")
    await pg.click("#pl-form button[type=submit]"); await pg.wait_for_timeout(700)
    ok("staff: can plan their own leave", 'Doctor' in await ev(TXT))
    await pg.screenshot(path=f"{SHOTS}/app12-staff-phone-board.png", full_page=False)
    ok("staff: phone week strip starts at today", await ev("(()=>{var s=document.querySelector(\"[data-pl-strip]\"),c=s&&s.querySelector(\"[data-pl-today-cell]\");return !c || s.scrollWidth<=s.clientWidth || (c.offsetLeft-s.offsetLeft-s.scrollLeft)<s.clientWidth})()"))
    ok("staff: no page errors", not errs, errs[:2]); await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__PLERR=true;"); ev=pg.evaluate
    await ev(GO,"pl"); await pg.wait_for_timeout(800)
    ok("before the database update: explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-pl-retry]')"))
    await ctx.close(); await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:110])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
