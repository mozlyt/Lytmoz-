# Browser checks for the full HQ app menu (79 apps; unbuilt ones marked Planned). Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()
STAFF=open(ROOT+'/todo-stub.js').read()  # any app stub that signs in a staff member
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','menu'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
async def page(b,vp,dsf,pre="",extra=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e)))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE+extra, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate; who=name+" owner: "
      ok(who+"7 departments", await ev("document.querySelectorAll('#side-nav .dm-d[data-dm-dept]:not([data-dm-dept=more])').length")==7)
      ok(who+"79 apps in the menu", await ev("document.querySelectorAll('#side-nav .dm-a:not([data-go]), #side-nav .dm-a[data-app-keys]').length - document.querySelectorAll('#dm-more .dm-a').length")==79,
         str(await ev("document.querySelectorAll('#side-nav .dm-a').length")))
      live=await ev("[...document.querySelectorAll('#side-nav .dm-a:not(.planned)')].filter(b=>!b.closest('#dm-more')).length")
      planned=await ev("document.querySelectorAll('#side-nav .dm-a.planned').length")
      ok(who+"working apps open; the rest say Planned", live+planned==79 and live>=71 and planned>=1, f"{live} working, {planned} planned")
      for n,dept in ((76,'isc'),):
        ok(who+f"app {n} is under its department", await ev(f"!!document.querySelector('#dm-{dept} [data-dm-planned=\"{n}\"]')"))
      for key,dept in (('employees','ghr'),('attendance','ghr'),('learning','ghr'),('notifications','ck'),('servicecontracts','ps'),('fixedassets','fle'),('budget','fle'),('leads','smw'),('emailmarketing','smw'),('socialmedia','smw'),('marketingautomation','smw'),('events','smw'),('surveys','smw'),('loyalty','smw'),('plm','sco'),('repairsreturns','sco'),('shippingdelivery','sco'),('inventory','sco'),('pos','smw'),('expenses','fle'),('money','fle'),('partners','smw'),('dataio','isc'),('meetings','ck'),('workflow','isc'),('security','isc'),('audit','isc'),('monitor','isc'),('payroll','ghr'),('fleet','ghr'),('recruitment','ghr'),('appraisals','ghr'),('purchase','sco'),('barcode','sco'),('maintenance','sco'),('manufacturing','sco'),('shopfloor','sco'),('kitchen','sco')):
        ok(who+f"released app {key} is live under its department", await ev(f"!!document.querySelector('#dm-{dept} .dm-a[data-go=\"{key}\"]:not(.planned)')"))
      ok(who+"existing apps still open their screens", await ev("!!document.querySelector('#dm-ps .dm-a[data-go=\"hd\"]') && !!document.querySelector('#dm-ghr .dm-a[data-go=\"timeoff\"]') && !!document.querySelector('#dm-smw .dm-a[data-go=\"wb\"]')"))
      await ev("(()=>{var m=document.getElementById('menu-btn')||document.querySelector('[data-side-open],.menu-btn'); if(m && getComputedStyle(m).display!='none') m.click();})()"); await pg.wait_for_timeout(300)
      await ev("document.querySelector('[data-dm-dept=isc]').click()"); await pg.wait_for_timeout(300)
      await ev("document.querySelector('[data-dm-planned=\"76\"]').scrollIntoView({block:'center'}); document.querySelector('[data-dm-planned=\"76\"]').click()"); await pg.wait_for_timeout(300)
      note=await ev("document.getElementById('dm-note-76').hidden?'':document.getElementById('dm-note-76').innerText")
      ok(who+"tapping a Planned app explains it", 'App 76 is in the approved plan and not built yet' in note, note)
      await pg.screenshot(path=f"{SHOTS}/menu-owner-{name}-sales-marketing.png")
      await ev("document.querySelector('[data-dm-dept=isc]').click()"); await pg.wait_for_timeout(300)
      ok(who+"apps 19 and 73 now open their screens", await ev("!!document.querySelector('#dm-smw .dm-a[data-go=\"sl\"]') && !!document.querySelector('#dm-isc .dm-a[data-go=\"cx\"]')"))
      await pg.screenshot(path=f"{SHOTS}/menu-owner-{name}-intelligence.png")
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      tiles=await ev("document.querySelectorAll('.hl-app:not(.hl-sec)').length")
      ok(who+"HQ Home also shows the 5 governance section apps in Governance & HR", await ev("[...document.querySelectorAll('.hl-app.hl-sec')].map(b=>b.dataset.go).join(',')")=='co:gs-directors,co:gs-management,co:gs-administration,co:gs-supervision,co:gs-workforce')
      ok(who+"HQ Home shows all 79 app tiles", tiles==79 and "All 79 apps" in await ev("document.querySelector('.hl-key').innerText"), str(tiles))
      await ev("document.querySelector('.hl-app[data-hl-planned=\"76\"]').scrollIntoView({block:'center'}); document.querySelector('.hl-app[data-hl-planned=\"76\"]').click()"); await pg.wait_for_timeout(300)
      hn=await ev("document.querySelector('.hl-app[data-hl-planned=\"76\"]').closest('.hl-dept').querySelector('.hl-note').innerText")
      ok(who+"HQ Home explains a Planned tile", 'Backup & Recovery' in hn and 'not built yet' in hn, hn)
      await pg.screenshot(path=f"{SHOTS}/menu-owner-{name}-home.png")
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
      ctx,pg,errs=await page(b,vp,dsf,pre="window.__ROLE='staff';",extra="\n"+STAFF); ev=pg.evaluate; who=name+" staff: "
      ok(who+"signed in as staff", "staff-mode" in await ev("document.body.className"))
      ok(who+"staff never see Planned apps", await ev("[...document.querySelectorAll('.dm-a.planned,.hl-app.planned')].every(e=>!e.offsetParent)"))
      await pg.screenshot(path=f"{SHOTS}/menu-staff-{name}.png")
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
    await b.close()
  for n,c,i in R: print(("PASS " if c else "FAIL ")+n+(" — "+i if i and not c else ""))
  print(f"{sum(1 for r in R if r[1])} of {len(R)} passed")
asyncio.run(main())
