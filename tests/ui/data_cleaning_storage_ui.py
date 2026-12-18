# Browser checks: App 49 Data Cleaning and App 50 Data & storage (owner; a staff member with data.clean; staff without it).
# Data comes from the real database functions (tests/ui/data-stub.js). Serve the repo on :8765 first.
import asyncio, json, sys, hashlib, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
ADMIN=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/data-stub.js').read()
SHOT='docs/evidence/data-cleaning-storage'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
DLG="()=>{var d=document.querySelector('.lz-dlg-wrap:not(.out) .lz-dlg');return d?d.innerText:''}"
ROWBTN="([p,t,a])=>{var r=[...document.querySelectorAll('[data-panel=\"'+p+'\"] .lzf-row')].find(x=>x.querySelector('summary').textContent.includes(t));if(!r)return 'no row';var b=r.querySelector(a);if(!b)return 'no button';r.open=true;b.click();return 'ok'}"
HAS="([p,t,a])=>{var r=[...document.querySelectorAll('[data-panel=\"'+p+'\"] .lzf-row')].find(x=>x.querySelector('summary').textContent.includes(t));return !!(r&&r.querySelector(a))}"
ONEROW="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');var t=p&&p.querySelector('.lzf-tabs,.own-tabs');if(!t)return 'no tabs';if(p.querySelector('.lzf-actions'))return 'stacked';var ys=[...t.children].filter(c=>!c.classList.contains('lzf-tab-sep')&&c.offsetParent).map(c=>Math.round(c.getBoundingClientRect().top+c.offsetHeight/2));return ys.every(y=>Math.abs(y-ys[0])<6)?'ok':'wrapped'}"
FIELDS="()=>{var f=document.querySelector('.lz-dlg form');return f?[...f.elements].map(e=>e.name).filter(Boolean):[]}"
OPTS="(n)=>{var e=document.querySelector('.lz-dlg form').elements[n];return e?[...e.options].map(o=>o.textContent):[]}"
async def page(b, vp, dsf, url, stub, role=None, perms=None, dcrole=None, bad=False):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf,service_workers="block"); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if dcrole: await pg.add_init_script("window.__DQROLE='"+dcrole+"';")
  if bad: await pg.add_init_script("window.__DSFULL=true;")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/formsubmit.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=stub, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/"+url); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def dialog_submit(pg, values):
  await pg.wait_for_selector('.lz-dlg form', timeout=4000)
  for k,v in values.items():
    await pg.evaluate("([k,v])=>{var f=document.querySelector('.lz-dlg form');var e=f.elements[k];if(e){e.value=v;e.dispatchEvent(new Event('input',{bubbles:true}));}}", [k,v])
  await pg.evaluate("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(800)
async def draw(pg):
  box=await pg.evaluate("()=>{var r=document.querySelector('[data-sg-canvas]').getBoundingClientRect();return [r.left,r.top,r.width,r.height]}")
  x,y,w,h=box; await pg.mouse.move(x+w*0.1,y+h*0.6); await pg.mouse.down()
  for i in range(1,25): await pg.mouse.move(x+w*(0.1+i*0.03), y+h*(0.6-0.3*((i%6)/6)))
  await pg.mouse.up()
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      # ================================================================ owner
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      ok(f"{name} owner: Apps 49 and 50 are working tiles on Home, 50 named Data & storage", await ev("!!document.querySelector('.hl-app[data-go=\"datacleaning\"]:not(.planned)')&&!!document.querySelector('.hl-app[data-go=\"datastorage\"]:not(.planned)')") and 'Data & storage' in await ev("(document.querySelector('.hl-app[data-go=\"datastorage\"]')||{}).textContent||''"))
      ny=await ev("()=>document.body.textContent.includes('Possible duplicates: 5')")
      ok(f"{name} owner: Needs you on Home shows the possible duplicates", ny)
      await ev(GO,"datacleaning"); await pg.wait_for_timeout(1200); t=await ev(TXT,'datacleaning')
      ok(f"{name} owner: Duplicates lists customers, suppliers, products, leads and client accounts", all(x in t for x in ['Customers with the same name: Ama Mensah','Suppliers with the same phone: 0244000000','Products with the same name: Massage oil 250ml','Leads with the same WhatsApp number','Client accounts with the same phone']), t[:500])
      ok(f"{name} owner: each record in a finding is shown with its details", 'Ama Mensah' in t and '+233 24 222 2222' in t and '1 sale(s)' in t, t[:600])
      ok(f"{name} owner: tabs and buttons share one sideways line", await ev(ONEROW,'datacleaning')=='ok', await ev(ONEROW,'datacleaning'))
      ok(f"{name} owner: only customers and suppliers offer Merge", await ev(HAS,['datacleaning','Customers with the same name','[data-dq-act="merge"]']) and await ev(HAS,['datacleaning','Suppliers with the same phone','[data-dq-act="merge"]']) and not await ev(HAS,['datacleaning','Products with the same name','[data-dq-act="merge"]']) and not await ev(HAS,['datacleaning','Client accounts','[data-dq-act="merge"]']))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-duplicates.png", full_page=True)
      await ev(ROWBTN,['datacleaning','Customers with the same name','[data-dq-act="merge"]']); await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG); ko=await ev(OPTS,'k')
      ok(f"{name} owner: merging customers explains what moves, what is removed, and that it cannot be undone", 'sales of the others move' in d and 'removed' in d and 'cannot be undone' in d and len(ko)==2 and any('Amasaman' in o for o in ko), [d[:300], ko])
      second=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.k.options].find(x=>/\\+233/.test(x.textContent));return o&&o.value}")
      first=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.k.options].find(x=>/Amasaman/.test(x.textContent));return o&&o.value}")
      await dialog_submit(pg,{'k':first})
      call=await ev(LAST,'dq_merge'); a=call and call[1] or {}
      ok(f"{name} owner: Merge keeps the chosen customer and merges the other", a.get('finding_','').startswith('customer_name:') and a.get('keep_')==int(first) and a.get('drop_')==[int(second)], call)
      await ev(ROWBTN,['datacleaning','Suppliers with the same phone','[data-dq-act="merge"]']); await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: merging suppliers says the others are closed and paid orders stay", 'closed, not removed' in d and 'paid purchase orders cannot change' in d, d[:300])
      await pg.evaluate("()=>{var b=[...document.querySelectorAll('.lz-dlg button')].find(x=>/Cancel|Not now|Close/.test(x.textContent));b&&b.click()}"); await pg.wait_for_timeout(400)
      await ev(ROWBTN,['datacleaning','Products with the same name','[data-dq-act="aside"]']); await dialog_submit(pg,{'r':'Different bottles'})
      call=await ev(LAST,'dq_dismiss'); ok(f"{name} owner: Not a problem sets the finding aside with the reason", call and call[1].get('finding_','').startswith('product_name:') and call[1].get('reason_')=='Different bottles' and call[1].get('undo_') is False, call)
      await ev(ROWBTN,['datacleaning','Leads with the same WhatsApp','[data-dq-act="open"]']); await pg.wait_for_timeout(700)
      ok(f"{name} owner: Open CRM goes to the CRM app", await ev("()=>!document.querySelector('[data-panel=\"leads\"]').hidden"))
      await ev(GO,"datacleaning"); await pg.wait_for_timeout(800)
      await ev(CLICK,'[data-panel="datacleaning"] [data-dq-tab="gaps"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'datacleaning')
      ok(f"{name} owner: Gaps lists the unreachable supplier and products with no price or cost", 'Supplier with no phone or email: Linen House' in t and 'Product for sale with no price: Towel' in t and 'no cost price' in t, t[:400])
      await ev(CLICK,'[data-panel="datacleaning"] [data-dq-tab="history"]'); await pg.wait_for_timeout(300)
      ok(f"{name} owner: History is empty before anything is done", 'Nothing yet' in await ev(TXT,'datacleaning'))
      # Data & storage
      await ev(GO,"datastorage"); await pg.wait_for_timeout(1000); t=await ev(TXT,'datastorage')
      ok(f"{name} owner: Data & storage shows database and files against the free plan", 'of 500 MB' in t and 'of 1 GB' in t and 'shared by every project' in t and 'Read-only' in t, t[:400])
      ok(f"{name} owner: records per app, storage areas and largest tables", 'Records per app' in t and 'POS customers' in t and 'hq-documents' in t and 'Largest tables' in t, t[:600])
      ok(f"{name} owner: a database under 80% shows no warning", not await ev("!!document.querySelector('[data-panel=\"datastorage\"] .ds-bar i.warn')"))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-storage.png", full_page=True)
      n0=len(await ev("()=>window.__RPC")); await ev(CLICK,'[data-panel="datastorage"] [data-ds-act="refresh"]'); await pg.wait_for_timeout(600)
      ok(f"{name} owner: Measure again reads again and changes nothing", [x[0] for x in (await ev("()=>window.__RPC"))[n0:] if x[0] not in ('needs_you',)]==['ds_context'])
      ok(f"{name} owner: no page errors or browser pop-ups", not errs, errs[:2]); await ctx.close()
      # ================================================================ near the limit
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN,bad=True); ev=pg.evaluate
      await ev(GO,"datastorage"); await pg.wait_for_timeout(1000)
      ok(f"{name} owner: at 86% of the database the bar turns to a warning", await ev("!!document.querySelector('[data-panel=\"datastorage\"] .ds-bar i.warn')") and '86%' in await ev(TXT,'datastorage'))
      ok(f"{name} near limit: no page errors", not errs, errs[:2]); await ctx.close()
      # ================================================================ staff with data.clean
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN,'staff',['data.clean'],'manager'); ev=pg.evaluate
      menu=await ev("()=>[...document.querySelectorAll('.ws-b[data-go]')].map(x=>x.dataset.go)")
      ok(f"{name} staff with data.clean: Data Cleaning is in the menu, Data & storage is not", 'datacleaning' in menu and 'datastorage' not in menu, menu[:14])
      await ev(CLICK,'.ws-b[data-go="datacleaning"]'); await pg.wait_for_timeout(1000); t=await ev(TXT,'datacleaning')
      ok(f"{name} staff with data.clean: the findings open", 'Customers with the same name' in t, t[:200])
      ok(f"{name} staff with data.clean: no page errors", not errs, errs[:2]); await ctx.close()
      # ================================================================ staff without it
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN,'staff',[],'manager'); ev=pg.evaluate
      menu=await ev("()=>[...document.querySelectorAll('.ws-b[data-go]')].map(x=>x.dataset.go)")
      ok(f"{name} staff: neither app is in the menu", 'datacleaning' not in menu and 'datastorage' not in menu, menu[:14])
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
