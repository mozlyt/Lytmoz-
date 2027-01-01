# Browser checks for switched-off apps (1 Jan 2027, Operations & Supply step 3): Kitchen Display, Manufacturing, Shop
# Floor and PLM leave the owner's menu and a staff member's workspace; other Operations apps stay. Serve the repo on :8765.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
STUBS=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/stock-money-stub.js').read()+"\n"+open('tests/ui/apps-off-stub.js').read()
SHOT='tests/ui/out/apps-off'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
SHOWN="(k)=>[...document.querySelectorAll('[data-go=\"'+k+'\"]')].filter(e=>!e.hidden&&e.offsetParent!==null).length"
LIVE="(k)=>{var st=document.getElementById('lz-apps-off'),sel=st&&st.textContent.indexOf('{')>0?st.textContent.slice(0,st.textContent.indexOf('{')):'';return [...document.querySelectorAll('.ws-b[data-go=\"'+k+'\"]')].filter(e=>!(sel&&e.matches(sel))).length}"
async def page(b, vp, dsf, role=None, perms=None, off=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if off is not None: await pg.add_init_script("window.__APPS_OFF="+json.dumps(off)+";")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=STUBS, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def open_ops(pg):
  await pg.evaluate("(()=>{var m=document.getElementById('menu-btn')||document.querySelector('[data-side-open],.menu-btn'); if(m && getComputedStyle(m).display!='none') m.click();})()"); await pg.wait_for_timeout(300)
  await pg.evaluate("(()=>{var d=document.querySelector('[data-dm-dept=ops]'); if(d && d.getAttribute('aria-expanded')!=='true') d.click(); d&&d.scrollIntoView({block:'start'});})()"); await pg.wait_for_timeout(400)
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch()
    for name,vp,dsf in (('phone',{'width':390,'height':844},3),('laptop',{'width':1366,'height':900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await open_ops(pg)
      for k in ('kitchen','manufacturing','shopfloor','plm'):
        ok(f"{name} owner: {k} is out of the menu", await ev(SHOWN,k)==0)
      for k in ('inventory','purchase','shippingdelivery','fleet','maintenance'):
        ok(f"{name} owner: {k} stays in the menu", await ev(SHOWN,k)>=1)
      await pg.screenshot(path=f"{SHOT}/1-{name}-owner-operations-menu.png")
      ok(f"{name} owner: no page errors", not errs, '; '.join(errs)[:300]); await ctx.close()
      ctx,pg,errs=await page(b,vp,dsf,off=[]); ev=pg.evaluate; await open_ops(pg)
      ok(f"{name} owner: with nothing switched off, all four show again", all([await ev(SHOWN,k)>=1 for k in ('kitchen','manufacturing','shopfloor','plm')]))
      await ctx.close()
    for off,label in ((None,'switched off'),([],'nothing switched off')):
      ctx,pg,errs=await page(b,{'width':390,'height':844},3,role='staff',perms=['pos.sell','production.manage','plm.view'],off=off); ev=pg.evaluate
      await pg.wait_for_timeout(1500)
      ok(f"staff ({label}): Point of Sale is in the workspace", await ev(LIVE,'pos')>=1)
      for k in ('kitchen','manufacturing','shopfloor','plm'):
        n=await ev(LIVE,k)
        ok(f"staff ({label}): {k} " + ("is out of the workspace" if off is None else "is in the workspace"), n==0 if off is None else n>=1, str(n))
      if off is None: await pg.screenshot(path=f"{SHOT}/2-phone-staff-workspace.png")
      ok(f"staff ({label}): no page errors", not errs, '; '.join(errs)[:300]); await ctx.close()
    await b.close()
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  '+i))
  f=sum(1 for x in R if not x[1]); print(f"{len(R)-f} passed, {f} failed"); sys.exit(1 if f else 0)
asyncio.run(main())
