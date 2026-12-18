# Browser checks for the owner's navigation request (18 Dec 2026): a refresh reopens the screen you were on, and Back
# returns to the same place on the screen instead of the top. Owner and staff, phone size.
# Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/maintenance-stub.js').read()+"\n"+open('tests/ui/manufacturing-stub.js').read()
SHOT='docs/evidence/navigation'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
OPEN="()=>{var p=document.querySelector('[data-panel]:not([hidden])');return p?p.dataset.panel:''}"
# Every app screen is made tall in the test, so there is a real place to come back to; the rule survives re-renders.
TALL="[data-panel] .lzf{min-height:4000px}"
async def page(b, role=None, perms=None, init=None):
  ctx=await b.new_context(viewport={"width":412,"height":915},device_scale_factor=2,service_workers="block"); pg=await ctx.new_page(); errs=[] # service workers blocked: HQ's offline cache would serve the real sign-in on refresh
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if init: await pg.add_init_script(init)
  await pg.add_init_script("document.addEventListener('DOMContentLoaded',function(){var s=document.createElement('style');s.textContent='"+TALL+"';document.head.appendChild(s);});")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def scroll(pg, y):
  await pg.evaluate("(y)=>window.scrollTo(0,y)", y); await pg.wait_for_timeout(300)
async def y(pg): return await pg.evaluate("Math.round(window.scrollY)")
def near(a, b): return abs(a-b) <= 3

async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    # ---------------------------------------------------------------- owner
    ctx,pg,errs=await page(b); ev=pg.evaluate
    ok("owner: a first visit opens Home", await ev(OPEN)=='home', await ev(OPEN))
    await ev(GO,"maintenance"); await pg.wait_for_timeout(1000); await scroll(pg, 1500)
    await ev(GO,"manufacturing"); await pg.wait_for_timeout(1000)
    ok("owner: a newly opened screen starts at the top", await ev(OPEN)=='manufacturing' and await y(pg)==0, [await ev(OPEN), await y(pg)])
    await scroll(pg, 800)
    await pg.go_back(); await pg.wait_for_timeout(1800)
    ok("owner: Back reopens Maintenance at the same place (1500)", await ev(OPEN)=='maintenance' and near(await y(pg),1500), [await ev(OPEN), await y(pg)])
    await pg.screenshot(path=f"{SHOT}/back-returns-to-place.png")
    await pg.go_forward(); await pg.wait_for_timeout(1800)
    ok("owner: Forward returns to Manufacturing at its place (800)", await ev(OPEN)=='manufacturing' and near(await y(pg),800), [await ev(OPEN), await y(pg)])
    # a quick tap straight after scrolling still saves the place
    await ev("(y)=>window.scrollTo(0,y)", 2200); await ev(GO,"maintenance"); await pg.wait_for_timeout(900)
    await pg.go_back(); await pg.wait_for_timeout(1800)
    ok("owner: a tap right after scrolling still comes back to the same place (2200)", await ev(OPEN)=='manufacturing' and near(await y(pg),2200), [await ev(OPEN), await y(pg)])
    # refresh
    await scroll(pg, 1700)
    await pg.reload(); await pg.wait_for_timeout(3500)
    ok("owner: a refresh reopens Manufacturing, not Home", await ev(OPEN)=='manufacturing', await ev(OPEN))
    ok("owner: … at the same place (1700)", near(await y(pg),1700), await y(pg))
    await pg.screenshot(path=f"{SHOT}/refresh-reopens-screen.png")
    await pg.go_back(); await pg.wait_for_timeout(1800)
    ok("owner: Back still works after the refresh (Maintenance)", await ev(OPEN)=='maintenance', await ev(OPEN))
    # scrolling by hand while it is restoring wins
    await ev(GO,"manufacturing"); await pg.wait_for_timeout(800); await scroll(pg, 600); await ev(GO,"maintenance"); await pg.wait_for_timeout(800)
    await pg.go_back(); await pg.wait_for_timeout(60); await pg.mouse.wheel(0, 900); await pg.wait_for_timeout(1500)
    ok("owner: scrolling by hand during the return is never fought", await ev(OPEN)=='manufacturing' and not near(await y(pg),600), await y(pg))
    ok("owner: no page errors", not errs, errs[:2]); await ctx.close()
    # ---------------------------------------------------------------- a different person in the same tab
    other="try{sessionStorage.setItem('lz-nav',JSON.stringify({o:'manufacturing',y:900,u:'someone-else'}))}catch(e){}"
    ctx,pg,errs=await page(b, init=other); ev=pg.evaluate
    ok("another person's saved screen is ignored: Home opens", await ev(OPEN)=='home' and await y(pg)==0, [await ev(OPEN), await y(pg)])
    ok("other person: no page errors", not errs, errs[:2]); await ctx.close()
    # ---------------------------------------------------------------- staff
    ctx,pg,errs=await page(b,'staff',[]); ev=pg.evaluate
    ok("staff: a first visit opens My Workspace", await ev(OPEN)=='ws', await ev(OPEN))
    await ev("()=>document.querySelector('.ws-b[data-go=\"maintenance\"]').click()"); await pg.wait_for_timeout(1000); await scroll(pg, 1200)
    await ev("()=>document.querySelector('.ws-b[data-go=\"shopfloor\"]').click()"); await pg.wait_for_timeout(1000)
    ok("staff: Shop Floor opens at the top", await ev(OPEN)=='shopfloor' and await y(pg)==0, [await ev(OPEN), await y(pg)])
    await pg.go_back(); await pg.wait_for_timeout(1800)
    ok("staff: Back reopens Maintenance at the same place (1200)", await ev(OPEN)=='maintenance' and near(await y(pg),1200), [await ev(OPEN), await y(pg)])
    await pg.reload(); await pg.wait_for_timeout(3500)
    ok("staff: a refresh reopens Maintenance at the same place", await ev(OPEN)=='maintenance' and near(await y(pg),1200), [await ev(OPEN), await y(pg)])
    await pg.go_back(); await pg.wait_for_timeout(1800)
    ok("staff: Back after the refresh goes to My Workspace", await ev(OPEN)=='ws', await ev(OPEN))
    ok("staff: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
