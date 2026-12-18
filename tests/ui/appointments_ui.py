# Browser checks for App 13 Appointments (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, json, os, datetime
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/appointments-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app13'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>{var r=document.getElementById('ap-root');if(!r)return '';return r.innerText+' '+[].map.call(r.querySelectorAll('.lzf-more dl'),function(d){return d.textContent}).join(' ')}"
TOMORROW=(datetime.date.today()+datetime.timedelta(days=1)).isoformat()
async def page(b,vp,dsf,pre=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs)); await pg.add_init_script(auto_js('Agreed on 5 pages'))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      ok(name+" owner: App 13 is no longer Planned", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"ap\"]')") and not await ev("!!document.querySelector('[data-dm-planned=\"13\"]')"))
      await ev(GO,"ap"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" owner: week agenda shows today's meetings in time order", t.find('Discovery call') < t.find('Website kickoff') and 'today' in t and '(not yet a client)' in t, t[:120].replace('\n',' | '))
      ok(name+" owner: manager sees the Everyone / Mine switch", 'Everyone' in t and 'Mine' in t)
      await pg.screenshot(path=f"{SHOTS}/app13-owner-{name}-week.png", full_page=False)
      await pg.click("[data-ap-new]"); await pg.wait_for_timeout(200)
      await pg.fill("#ap-form [name=title]","Logo review"); await pg.check("#ap-form [name=whok][value=client]"); await pg.select_option("#ap-form [name=client]","c1"); await pg.wait_for_timeout(100)
      ok(name+" owner: choosing a client lists that client's projects", 'Bakery website' in await ev("document.querySelector('#ap-form [name=project]').innerText"))
      await pg.fill("#ap-form [name=day]",TOMORROW); await pg.fill("#ap-form [name=t1]","11:00"); await pg.fill("#ap-form [name=t2]","10:00"); await pg.click("#ap-form button[type=submit]"); await pg.wait_for_timeout(200)
      ok(name+" owner: ending before starting is stopped before saving", 'end after it starts' in await ev(TXT) and not await ev("__RPC.some(c=>c[0]==='ap_save')"))
      await pg.fill("#ap-form [name=t2]","12:00"); await pg.select_option("#ap-form [name=kind]","video"); await pg.fill("#ap-form [name=loc]","http://x"); await pg.click("#ap-form button[type=submit]"); await pg.wait_for_timeout(200)
      ok(name+" owner: a non-https video link is stopped", 'must start with https' in await ev(TXT))
      await pg.fill("#ap-form [name=loc]","https://meet.example.com/abc"); await pg.select_option("#ap-form [name=project]","1"); await pg.evaluate("document.querySelector('#ap-form details').open=true")
      await pg.check("#ap-form [name=att][value=s2]"); await ev("window.__CLASH=true"); await pg.click("#ap-form button[type=submit]"); await pg.wait_for_timeout(500)
      ok(name+" owner: a double-booking refusal is shown on the form", 'already has' in await ev(TXT)); await ev("window.__CLASH=false")
      await pg.click("#ap-form button[type=submit]"); await pg.wait_for_timeout(800)
      c=await ev("__RPC.filter(c=>c[0]==='ap_save').map(c=>c[1])"); t=await ev(TXT)
      ok(name+" owner: Book it sends ap_save with client, project, video link and attendee, then opens it", c and c[-1]['client_']=='c1' and c[-1]['project_']==1 and c[-1]['location_kind_']=='video' and c[-1]['attendees_']==['s2'] and 'Logo review' in t and 'join link' in t, json.dumps(c[-1:])[:120])
      await pg.screenshot(path=f"{SHOTS}/app13-owner-{name}-detail.png", full_page=False)
      await pg.click("[data-ap-st='confirmed']"); await pg.wait_for_timeout(600)
      ok(name+" owner: Confirm sends ap_set_status and history shows it", await ev("__RPC.some(c=>c[0]==='ap_set_status'&&c[1].status_==='confirmed')") and 'confirmed it' in await ev(TXT))
      await pg.click("[data-ap-edit]"); await pg.wait_for_timeout(200); await pg.fill("#ap-form [name=t1]","13:00"); await pg.fill("#ap-form [name=t2]","14:00"); await pg.click("#ap-form button[type=submit]"); await pg.wait_for_timeout(700)
      c=await ev("__RPC.filter(c=>c[0]==='ap_save').map(c=>c[1])")
      ok(name+" owner: reschedule keeps the appointment id and records the move", c[-1]['aid'] is not None and 'moved it to' in await ev(TXT), json.dumps(c[-1:])[:100])
      await pg.click("[data-ap-st='cancelled']"); await pg.wait_for_timeout(600)
      ok(name+" owner: Cancel asks the reason and closes it", 'Cancelled' in await ev(TXT) and not await ev("!!document.querySelector('[data-ap-st]')"))
      await pg.click("[data-ap-back]"); await pg.wait_for_timeout(600); await pg.click("[data-ap-open='2']"); await pg.wait_for_timeout(600)
      ok(name+" owner: a meeting that has started offers Mark done and No-show", await ev("!!document.querySelector('[data-ap-st=completed]')") and await ev("!!document.querySelector('[data-ap-st=no_show]')"))
      await pg.click("[data-ap-st='completed']"); await pg.wait_for_timeout(600)
      ok(name+" owner: Mark done saves the outcome", 'Agreed on 5 pages' in await ev(TXT))
      await pg.click("[data-ap-back]"); await pg.wait_for_timeout(500); await pg.click("[data-ap-week='7']"); await pg.wait_for_timeout(600)
      ok(name+" owner: next week shows the empty message and a This week button", 'No appointments this week' in await ev(TXT) and 'This week' in await ev(TXT))
      ok(name+" owner: page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(name+" owner: no page errors", not errs, errs[:2]); await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';"); ev=pg.evaluate
    ok("staff: one HQ menu with an Appointments entry", await ev("document.querySelectorAll('.hq-nav').length")==1 and await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.ap-staff');return !!b&&getComputedStyle(b).display!=='none'})()"))
    await pg.click(".hq-nav .nav-i.ap-staff"); await pg.wait_for_timeout(800); t=await ev(TXT)
    ok("staff: sees only meetings they are part of, no Everyone switch", 'Website kickoff' in t and 'Discovery call' not in t and 'Everyone' not in t)
    await pg.click("[data-ap-new]"); await pg.wait_for_timeout(200)
    ok("staff without client access books a prospect by name (no client list, no organiser picker)", await ev("!document.querySelector('#ap-form [name=client]') && !document.querySelector('#ap-form [name=org]')"))
    await pg.screenshot(path=f"{SHOTS}/app13-staff-phone-new.png", full_page=False)
    ok("staff: no page errors", not errs, errs[:2]); await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__APERR=true;"); ev=pg.evaluate
    await ev(GO,"ap"); await pg.wait_for_timeout(800)
    ok("before the database update: explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-ap-retry]')"))
    await ctx.close(); await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:110])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
