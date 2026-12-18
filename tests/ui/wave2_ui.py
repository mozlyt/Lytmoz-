# Wave 2 browser checks: Apps 67 Budgets & Forecasting, 68 Fixed Assets, 57 Service Contracts & SLAs.
# Owner and staff, phone and desktop. Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/wave2-stub.js').read()
SHOT='docs/evidence/wave2'
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
PANEL="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
APPS=[('budget','Budgets & Forecasting','January operating budget',67),('fixedassets','Fixed Assets','Office laptop',68),('servicecontracts','Service Contracts & SLAs','Website care plan',57)]
async def page(b, vp, dsf, role=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(1000)
      for key,label,needle,no in APPS:
        ok(f"{name} owner: App {no} {label} is a working tile on Home (not Planned)", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", key))
      for key,label,needle,no in APPS:
        await ev(GO,key); await pg.wait_for_timeout(1200); t=await ev(PANEL,key)
        if key=='budget':
          await ev("document.querySelector('[data-panel=\"budget\"] [data-btab=\"saved\"]').click()"); await pg.wait_for_timeout(500); t=await ev(PANEL,key)
        ok(f"{name} owner: {label} uses the institutional heading and sideways tab row", await ev("(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return !!p.querySelector('.head h2.serif')&&(k==='servicecontracts'||!!p.querySelector('.own-tabs .own-tab[aria-current=\"page\"]'))}", key))
        ok(f"{name} owner: {label} opens and shows its data", needle in t and 'Active staff access is required' not in t, t[:120].replace('\n',' | '))
        await pg.screenshot(path=f"{SHOT}/w2-{name}-owner-{key}.png", full_page=False)
        ok(f"{name} owner: {label} fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      ctx,pg,errs=await page(b,vp,dsf,'staff'); ev=pg.evaluate
      for key,label,needle,no in APPS:
        ok(f"{name} staff: {label} is not in the workspace of staff without its permission", await ev("(k)=>!document.querySelector('.ws-b[data-go=\"'+k+'\"]')", key))
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
