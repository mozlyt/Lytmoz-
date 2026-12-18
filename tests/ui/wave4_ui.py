# Wave 4 browser checks: Apps 64 Product Lifecycle, 65 Repairs & Returns, 66 Shipping & Delivery. Owner on phone and
# desktop; a staff member with Repairs and Shipping access gets the handed-over work in the inbox and My Day; staff
# without permissions do not see the apps. Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/wave4-stub.js').read()
SHOT='docs/evidence/wave4'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
PANEL="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
APPS=[('plm','Product Lifecycle','Starter kit',64),('repairsreturns','Repairs & Returns','RP-1',65),('shippingdelivery','Shipping & Delivery','DLV-1',66)]
MANAGER='00000000-0000-0000-0000-0000000000b1'
async def page(b, vp, dsf, role=None, perms=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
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
        ok(f"{name} owner: {label} uses the institutional heading and sideways tab row", await ev("(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return !!p.querySelector('.head h2.serif')&&!!p.querySelector('.own-tabs .own-tab[aria-current=\"page\"]')}", key))
        ok(f"{name} owner: {label} opens and shows its data", needle in t and 'Active staff access is required' not in t and 'needs its database' not in t, t[:160].replace('\n',' | '))
        await pg.screenshot(path=f"{SHOT}/w4-{name}-owner-{key}.png", full_page=False)
        ok(f"{name} owner: {label} fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      # Repairs: the owner hands a case to a team member with Repairs access
      await ev(GO,'repairsreturns'); await pg.wait_for_timeout(800)
      opts=await ev("[...document.querySelectorAll('[data-panel=\"repairsreturns\"] form.rr-assign select[name=handler] option')].map(o=>o.textContent)")
      ok(f"{name} owner: the 'Handled by' list offers only people with Repairs access", 'Mana Manager' in opts and 'Ama Staff' not in opts, opts)
      await ev("(id)=>{var f=document.querySelector('[data-panel=\"repairsreturns\"] form.rr-assign');f.handler.value=id;f.requestSubmit();}", MANAGER); await pg.wait_for_timeout(800)
      call=await ev("(window.__RPC||[]).filter(x=>x[0]==='rr_case_assign').pop()||null")
      ok(f"{name} owner: assigning sends the handler to the database", call and call[1].get('handler_')==MANAGER, call)
      await ev(GO,'shippingdelivery'); await pg.wait_for_timeout(800)
      await ev("document.querySelector('[data-panel=\"shippingdelivery\"] [data-sd-tab=\"history\"]').click()"); await pg.wait_for_timeout(500)
      ok(f"{name} owner: Shipping marks the history tab as current when it is open", await ev("(document.querySelector('[data-panel=\"shippingdelivery\"] .own-tab[aria-current=\"page\"]')||{}).textContent==='Delivery history'"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # Staff member with Repairs and Shipping access: notifications + My Day
      ctx,pg,errs=await page(b,vp,dsf,'staff',['repairs.manage','deliveries.manage']); ev=pg.evaluate
      await pg.wait_for_timeout(800)
      md=await ev("(document.getElementById('wsx-myday')||{}).innerText||''")
      ok(f"{name} staff: My Day counts the repair case and delivery handed to them", 'Repair & return cases' in md and 'Deliveries' in md and 'DLV-1' in md, md[:240].replace('\n',' | '))
      await pg.screenshot(path=f"{SHOT}/w4-{name}-staff-myday.png", full_page=False)
      await ev("document.querySelector('#wsx-myday [data-go=\"shippingdelivery\"]').click()"); await pg.wait_for_timeout(1200)
      t=await ev(PANEL,'shippingdelivery')
      ok(f"{name} staff: tapping the delivery opens Shipping & Delivery", 'DLV-1' in t, t[:120].replace('\n',' | '))
      ok(f"{name} staff: Repairs and Shipping buttons are in their workspace", await ev("!!document.querySelector('.ws-b[data-go=\"repairsreturns\"]')&&!!document.querySelector('.ws-b[data-go=\"shippingdelivery\"]')"))
      await ev("document.querySelector('.ws-b[data-go=\"notifications\"]').click()"); await pg.wait_for_timeout(1200)
      ok(f"{name} staff: the inbox has both assignments with Open buttons to the right apps", await ev("!!document.querySelector('[data-panel=\"notifications\"] [data-go=\"repairsreturns\"]')&&!!document.querySelector('[data-panel=\"notifications\"] [data-go=\"shippingdelivery\"]')"))
      await pg.screenshot(path=f"{SHOT}/w4-{name}-staff-inbox.png", full_page=False)
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
      # Staff without permissions
      ctx,pg,errs=await page(b,vp,dsf,'staff'); ev=pg.evaluate
      for key,label,needle,no in APPS:
        ok(f"{name} staff: {label} is not in the workspace of staff without its permission", await ev("(k)=>!document.querySelector('.ws-b[data-go=\"'+k+'\"]')", key))
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
