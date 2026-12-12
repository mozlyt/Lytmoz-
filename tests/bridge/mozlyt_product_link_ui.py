# Browser checks for MOZLYT's Ghana shop opening one product from a link (gh/shop.html?p=<product number>), the link
# Lytmoz marketplaces use for "Buy". Serve a MOZLYT checkout on :8766 first (MOZLYT_DIR). No live calls: MOZLYT's
# database is replaced by a small copy of its real public catalogue.
import asyncio, os, json
from playwright.async_api import async_playwright
SHOTS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','docs','evidence','mozlyt-link'); os.makedirs(SHOTS,exist_ok=True)
CAT=[{"id":1,"name":"Full-Body Massage Chair","photo":None,"video":None,"photos":[],"status":"available","weight":40,"category":"Massage tools and recovery","rating_n":1,"rating_avg":5,"description":None,"suggested_price":2500},
 {"id":2,"name":"Acupressure Mat and Pillow Set","photo":None,"video":None,"photos":[],"status":"available","weight":1.2,"category":"Massage tools and recovery","rating_n":1,"rating_avg":5,"description":None,"suggested_price":300},
 {"id":40,"name":"Height and Weight Scale","photo":None,"video":None,"photos":[],"status":"available","weight":0.5,"category":"Nutrition","rating_n":1,"rating_avg":5,"description":None,"suggested_price":300},
 {"id":120,"name":"Cable Crossover Machine","photo":None,"video":None,"photos":[],"status":"available","weight":3,"category":"Fitness equipment","rating_n":0,"rating_avg":None,"description":None,"suggested_price":None},
 {"id":300,"name":"Kinky Twist Hair","photo":None,"video":None,"photos":[],"status":"sold out","weight":0.7,"category":"Hair care and wigs","rating_n":0,"rating_avg":None,"description":None,"suggested_price":None}]
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
async def fake(route):
  u=route.request.url
  if 'get_country_catalog' in u: return await route.fulfill(body=json.dumps(CAT), content_type="application/json")
  if '/rest/v1/rpc/' in u: return await route.fulfill(body="null", content_type="application/json")
  return await route.fulfill(body="[]", content_type="application/json")
async def open_(b,vp,q):
  ctx=await b.new_context(viewport=vp,device_scale_factor=2,service_workers="block"); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e)))
  await pg.route("**/*.supabase.co/**", fake); await pg.route("**/img/**", lambda r: r.fulfill(status=404, body=""))
  await pg.goto("http://localhost:8766/gh/shop.html"+q); await pg.wait_for_timeout(3500); return ctx,pg,errs
MODAL="(()=>{var m=document.getElementById('pmod');return m&&!m.hidden?document.getElementById('pname').textContent:''})()"
TOAST="(document.getElementById('toast')||{}).textContent||''"
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp in (("phone",{"width":412,"height":915}),("desktop",{"width":1366,"height":900})):
      ctx,pg,base=await open_(b,vp,""); who=name+": "
      ok(who+"the shop opens normally without a link", await pg.evaluate(MODAL)=='' and 'Full-Body Massage Chair' in await pg.evaluate("document.body.innerText"))
      await ctx.close()
      ctx,pg,errs=await open_(b,vp,"?p=40")
      ok(who+"?p=40 opens that product", await pg.evaluate(MODAL)=='Height and Weight Scale')
      ok(who+"with its price and Add to list", 'GH₵ 300' in await pg.evaluate("document.getElementById('pprice').textContent") and await pg.evaluate("!!document.querySelector('#pact .pbtn')"))
      await pg.screenshot(path=f"{SHOTS}/shop-{name}-p40.png")
      await pg.click("#pact .pbtn"); await pg.wait_for_timeout(400)
      ok(who+"adding it to the list still works", 'added to your list' in await pg.evaluate(TOAST))
      if await pg.evaluate(MODAL): await pg.click("#px"); await pg.wait_for_timeout(300)
      ok(who+"after it, the whole shop is behind it", await pg.evaluate(MODAL)=='' and 'Acupressure Mat and Pillow Set' in await pg.evaluate("document.body.innerText"))
      ok(who+"no page errors beyond the shop's own", len(errs)<=len(base), "; ".join(errs[:3]))
      await ctx.close()
      ctx,pg,errs=await open_(b,vp,"?p=300")
      ok(who+"a sold-out product opens marked sold out", await pg.evaluate(MODAL)=='Kinky Twist Hair' and 'Sold out' in await pg.evaluate("document.getElementById('pact').textContent"))
      await ctx.close()
      ctx,pg,errs=await open_(b,vp,"?p=99999")
      ok(who+"a product no longer in the shop: the shop, and a short note", await pg.evaluate(MODAL)=='' and 'no longer in the shop' in await pg.evaluate(TOAST))
      await ctx.close()
      for bad in ("?p=abc","?p=1;alert(1)","?p=-1","?p="):
        ctx,pg,errs=await open_(b,vp,bad)
        ok(who+f"an odd link {bad} is ignored", await pg.evaluate(MODAL)=='' and 'no longer' not in await pg.evaluate(TOAST))
        await ctx.close()
      ctx,pg,errs=await open_(b,vp,"?p=1&from=lytmoz-market")
      ok(who+"extra words in the link do not get in the way", await pg.evaluate(MODAL)=='Full-Body Massage Chair')
      await ctx.close()
    await b.close()
  for n,c,i in R: print(("PASS " if c else "FAIL ")+n+(" — "+i if i and not c else ""))
  print(f"{sum(1 for r in R if r[1])} of {len(R)} passed")
try: asyncio.run(main())
finally:
  if len(R)<26:
    for n,c,i in R: print(("PASS " if c else "FAIL ")+n+(" — "+i if i and not c else ""))
