# Browser checks for App 11 Timesheets (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, json, os
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/timesheets-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app11'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>{var r=document.getElementById('ts-root');if(!r)return '';return r.innerText+' '+[].map.call(r.querySelectorAll('.lzf-more dl'),function(d){return d.textContent}).join(' ')}"
async def page(b,vp,dsf,pre=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs)); await pg.add_init_script(auto_js('Split the workshop time'))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf,"window.__ROLE='staff';"); ev=pg.evaluate
      ok(name+" staff: Timesheets entry in the workspace menu", await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.ts-staff');return !!b&&getComputedStyle(b).display!=='none'})()"))
      await pg.click(".hq-nav .nav-i.ts-staff"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" staff: My week shows status, totals and logged time", 'Not submitted' in t and 'Total 2h 30m' in t and 'Build home page' in t, t[:100].replace('\n',' | '))
      ok(name+" staff: no Hours report tab for staff", 'Hours report' not in t)
      await pg.fill("#ts-form [name=hours]","30"); await pg.click("#ts-form button[type=submit]"); await pg.wait_for_timeout(200)
      ok(name+" staff: more than 24 hours is stopped before saving", 'between 0.25 and 24' in await ev(TXT) and not await ev("__RPC.some(c=>c[0]==='ts_log')"))
      await pg.fill("#ts-form [name=hours]","1.5"); await pg.select_option("#ts-form [name=task]",""); await pg.fill("#ts-form [name=note]","")
      await pg.click("#ts-form button[type=submit]"); await pg.wait_for_timeout(200)
      ok(name+" staff: other work without a description is stopped", 'describe the work' in await ev(TXT))
      await pg.select_option("#ts-form [name=task]","t:11"); await pg.click("#ts-form button[type=submit]"); await pg.wait_for_timeout(700)
      c=await ev("__RPC.filter(c=>c[0]==='ts_log').map(c=>c[1])"); t=await ev(TXT)
      ok(name+" staff: Add time sends ts_log in minutes, billable for project task", c and c[-1]['minutes_']==90 and c[-1]['task']==11 and c[-1]['billable_']==True and 'Total 4h' in t, json.dumps(c[-1:])[:110])
      await pg.screenshot(path=f"{SHOTS}/app11-staff-{name}-week.png", full_page=False)
      await pg.click("[data-ts-edit='1']"); await pg.wait_for_timeout(200)
      ok(name+" staff: Edit fills the form", await ev("document.querySelector('#ts-form [name=hours]').value")=='2.5')
      await pg.fill("#ts-form [name=hours]","3"); await pg.click("#ts-form button[type=submit]"); await pg.wait_for_timeout(600)
      c=await ev("__RPC.filter(c=>c[0]==='ts_log').map(c=>c[1])")
      ok(name+" staff: edit sends the entry id", c[-1]['eid']==1 and c[-1]['minutes_']==180, json.dumps(c[-1:])[:110])
      await pg.click("[data-ts-del='1']"); await pg.wait_for_timeout(600)
      ok(name+" staff: Remove deletes the entry", await ev("__RPC.some(c=>c[0]==='ts_delete'&&c[1].eid===1)") and 'Hero section' not in await ev(TXT))
      await pg.click("[data-ts-submit]"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(name+" staff: Submit locks the week (no form, no edit buttons)", 'Waiting for approval' in t and not await ev("!!document.querySelector('#ts-form')") and 'locked until' in t)
      await pg.click("[data-ts-week='-7']"); await pg.wait_for_timeout(600)
      ok(name+" staff: previous week opens with a Next button", 'Next week' in await ev(TXT))
      await pg.click("[data-ts-week='7']"); await pg.wait_for_timeout(600)
      ok(name+" staff: this week has no Next button", 'Next week' not in await ev(TXT))
      ok(name+" staff: page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(name+" staff: no page errors", not errs, errs[:2]); await ctx.close()
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      ok(name+" owner: App 11 is no longer Planned in the side menu", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"ts\"]')") and not await ev("!!document.querySelector('[data-dm-planned=\"11\"]')"))
      await ev(GO,"ts"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" owner: opens on Approvals with the waiting week", 'Approvals (1)' in t and 'Kofi Boateng' in t and '8h' in t, t[:100].replace('\n',' | '))
      ok(name+" owner: no My week tab for the owner", 'My week' not in t)
      await pg.screenshot(path=f"{SHOTS}/app11-owner-{name}-approvals.png", full_page=False)
      await pg.click("[data-ts-open]"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(name+" owner: opens the week read-only with entries", 'Client workshop prep' in t and not await ev("!!document.querySelector('#ts-form')") and not await ev("!!document.querySelector('[data-ts-edit]')"))
      await pg.click("[data-ts-decide='0']"); await pg.wait_for_timeout(700)
      c=await ev("__RPC.filter(c=>c[0]==='ts_decide').map(c=>c[1])")
      ok(name+" owner: Return asks for the reason and sends ts_decide", c and c[-1]['approve']==False and c[-1]['note_']=='Split the workshop time', json.dumps(c[-1:]))
      ok(name+" owner: queue empties afterwards", 'No timesheets are waiting' in await ev(TXT))
      await pg.click("[data-ts-tab='report']"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(name+" owner: Hours report shows totals and tables", 'By project' in t and 'By person' in t and 'Total' in t)
      await pg.check("#ts-rep [name=sub]"); await pg.click("#ts-rep button"); await pg.wait_for_timeout(600)
      c=await ev("__RPC.filter(c=>c[0]==='ts_report').map(c=>c[1])")
      ok(name+" owner: report filters are sent", c[-1]['include_submitted']==True and c[-1]['from_'] and c[-1]['to_'], json.dumps(c[-1:]))
      await pg.screenshot(path=f"{SHOTS}/app11-owner-{name}-report.png", full_page=False)
      ok(name+" owner: page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(name+" owner: no page errors", not errs, errs[:2]); await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';window.__TSERR=true;"); ev=pg.evaluate
    await pg.click(".hq-nav .nav-i.ts-staff"); await pg.wait_for_timeout(800)
    ok("before the database update: explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-ts-retry]')"))
    await ctx.close(); await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:110])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
  if not all(r[1] for r in R): sys.exit(1)
