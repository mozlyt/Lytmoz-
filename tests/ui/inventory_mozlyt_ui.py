# Browser checks for MOZLYT products in Inventory (App 26, 1 Jan 2027): owner on a phone and a laptop. Add from
# MOZLYT looks the product up through the door and adds it with MOZLYT's prices; low stock offers Order more, which
# opens Purchase; a delivered MOZLYT order shows as "Sold online". Serve the repo on :8765 first.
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
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
FOUND=[{"id":7,"name":"Handheld Massage Gun (Pink or Cream)","category":"Massage tools","shop_price":450,"wholesale":150,"suggested":None},
       {"id":93,"name":"Percussion Mini Massage Gun","category":"Massage tools","shop_price":None,"wholesale":120,"suggested":300}]
async def page(b, vp, dsf):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]; asked=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  async def bridge(r):
    body=json.loads(r.request.post_data or '{}'); asked.append(body)
    await r.fulfill(body=json.dumps({"data":FOUND if body.get('action')=='find' else []}), content_type="application/json")
  await pg.route("**/functions/v1/biz-bridge", bridge)
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs, asked
async def fill(pg, values):
  await pg.wait_for_selector('.lz-dlg form', timeout=4000)
  for k,v in values.items():
    await pg.evaluate("([k,v])=>{var f=document.querySelector('.lz-dlg form');var e=f.elements[k];if(e){e.value=v;e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}));}}", [k,v])
async def submit(pg):
  await pg.evaluate("()=>{var f=document.querySelector('.lz-dlg form');(f.querySelector('button[type=submit]')||f.querySelector('.btn.pri')).click();}")
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch()
    for name,vp,dsf in (('phone',{'width':390,'height':844},3),('laptop',{'width':1366,'height':900},1)):
      ctx,pg,errs,asked=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"inventory"); await pg.wait_for_timeout(1200); t=await ev(TXT,'inventory')
      ok(f"{name}: Inventory shows Add from MOZLYT", await ev("!!document.querySelector('[data-panel=\"inventory\"] [data-sm-act=\"from-business\"]')"))
      ok(f"{name}: low stock on the MOZLYT product offers Order more", 'Running low' in t and 'Percussion Mini Massage Gun' in t and await ev("!!document.querySelector('[data-panel=\"inventory\"] [data-sm-act=\"order-more\"]')"), t[:200])
      ok(f"{name}: a delivered MOZLYT order shows as Sold online", 'Sold online · 1' in t and 'MOZLYT order #412 delivered' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/1-{name}-inventory-low-stock.png", full_page=True)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-act="from-business"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      await pg.screenshot(path=f"{SHOT}/2-{name}-look-up.png")
      await fill(pg,{'q':'massage gun'}); await submit(pg); await pg.wait_for_timeout(900)
      ok(f"{name}: the look-up goes through the MOZLYT door", any(x.get('business')=='mozlyt' and x.get('part')=='products' and x.get('action')=='find' and x.get('args',{}).get('p_q')=='massage gun' for x in asked), json.dumps(asked)[:200])
      opts=await ev("()=>{var s=document.querySelector('.lz-dlg form [name=ref]');return s?[...s.options].map(o=>o.textContent):[]}")
      ok(f"{name}: the two matches are offered with MOZLYT's price", len(opts)==2 and 'GH₵450.00' in opts[0], json.dumps(opts, ensure_ascii=False))
      price=await ev("()=>document.querySelector('.lz-dlg form [name=price]').value"); cost=await ev("()=>document.querySelector('.lz-dlg form [name=cost]').value")
      ok(f"{name}: price and cost start at MOZLYT's shop and wholesale prices", price=='450' and cost=='150', price+' '+cost)
      await pg.screenshot(path=f"{SHOT}/3-{name}-pick-product.png")
      await fill(pg,{'low':'4'}); await submit(pg); await pg.wait_for_timeout(900)
      last=await ev(LAST,'inv_product_link')
      ok(f"{name}: Add to Inventory links product 7 with the prices shown", last and last[1]=={'business_':'mozlyt','ref_':'7','name_':'Handheld Massage Gun (Pink or Cream)','price_':450,'cost_':150,'low_stock_':4}, json.dumps(last, ensure_ascii=False))
      await pg.screenshot(path=f"{SHOT}/4-{name}-added.png")
      await pg.wait_for_timeout(1500)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-tab="products"]'); await pg.wait_for_timeout(400); t=await ev(TXT,'inventory')
      ok(f"{name}: the product list marks the MOZLYT product", 'MOZ-93 · from MOZLYT' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/5-{name}-products.png", full_page=True)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-home]'); await pg.wait_for_timeout(600)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-act="order-more"]'); await pg.wait_for_timeout(1500)
      ok(f"{name}: Order more opens Purchase", await ev("(()=>{var p=document.querySelector('[data-panel=\"purchase\"]');return !!p&&!p.hidden})()"))
      await pg.screenshot(path=f"{SHOT}/6-{name}-purchase.png", full_page=True)
      ok(f"{name}: no page errors or browser pop-ups", not errs, '; '.join(errs)[:300])
      await ctx.close()
    await b.close()
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  '+i))
  f=sum(1 for x in R if not x[1]); print(f"{len(R)-f} passed, {f} failed"); sys.exit(1 if f else 0)
asyncio.run(main())
