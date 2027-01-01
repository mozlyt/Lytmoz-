# Browser checks for MOZLYT head-office products in Inventory (App 26, 1 Jan 2027): owner on a phone and a laptop.
# MOZLYT's admin products are already in Inventory (synced, no picking by hand); low stock offers Order more, which
# opens Purchase; a confirmed franchise stock order shows as "To a franchise". Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/stock-money-stub.js').read()+"\n"+open('tests/ui/inventory-mozlyt-stub.js').read()
SHOT='tests/ui/out/inventory-mozlyt'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
async def page(b, vp, dsf):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]; bridge=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  pg.on("request", lambda r: bridge.append(r.url) if 'biz-bridge' in r.url else None)
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs, bridge
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch()
    for name,vp,dsf in (('phone',{'width':390,'height':844},3),('laptop',{'width':1366,'height':900},1)):
      ctx,pg,errs,bridge=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"inventory"); await pg.wait_for_timeout(1200); t=await ev(TXT,'inventory')
      ok(f"{name}: no button to pick MOZLYT products by hand", 'Add from MOZLYT' not in t and not await ev("!!document.querySelector('[data-sm-act=\"from-business\"]')"))
      ok(f"{name}: the low MOZLYT product is under Running low with Order more", 'Running low' in t and 'Percussion Mini Massage Gun' in t and await ev("!!document.querySelector('[data-panel=\"inventory\"] [data-sm-act=\"order-more\"]')"), t[:200])
      ok(f"{name}: a confirmed franchise stock order shows as To a franchise", 'To a franchise · 1' in t and 'Stock order FPO-21 to MOZLYT Kumasi' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/1-{name}-inventory-home.png", full_page=True)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-tab="products"]'); await pg.wait_for_timeout(500); t=await ev(TXT,'inventory')
      ok(f"{name}: synced products are marked from MOZLYT", 'MOZ-7 · from MOZLYT' in t and 'MOZ-93 · from MOZLYT' in t, t[:300])
      ok(f"{name}: a product MOZLYT stopped selling shows as not sold any more", 'MOZ-94 · from MOZLYT · not sold any more' in t, t[:400])
      await pg.screenshot(path=f"{SHOT}/2-{name}-products.png", full_page=True)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-home]'); await pg.wait_for_timeout(600)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-act="order-more"]'); await pg.wait_for_timeout(1500)
      ok(f"{name}: Order more opens Purchase", await ev("(()=>{var p=document.querySelector('[data-panel=\"purchase\"]');return !!p&&!p.hidden})()"))
      await pg.screenshot(path=f"{SHOT}/3-{name}-purchase.png", full_page=True)
      ok(f"{name}: Inventory never calls MOZLYT from the page", not bridge, ' '.join(bridge)[:200])
      ok(f"{name}: no page errors or browser pop-ups", not errs, '; '.join(errs)[:300])
      await ctx.close()
    await b.close()
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  '+i))
  f=sum(1 for x in R if not x[1]); print(f"{len(R)-f} passed, {f} failed"); sys.exit(1 if f else 0)
asyncio.run(main())
