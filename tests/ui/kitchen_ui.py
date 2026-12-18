# Browser checks: App 33 Kitchen Display. Owner on phone and desktop; a sales manager (pos.manage);
# a seller at the counter (pos.sell); kitchen staff (kitchen.work).
# Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/kitchen-stub.js').read()
SHOT='docs/evidence/kitchen'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
DLG="()=>{var d=document.querySelector('.lz-dlg');return d?d.innerText:''}"
async def page(b, vp, dsf, role=None, perms=None, mtrole=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if mtrole: await pg.add_init_script("window.__KDROLE='"+mtrole+"';")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def dialog_submit(pg, values):
  await pg.wait_for_selector('.lz-dlg form', timeout=4000)
  for k,v in values.items():
    await pg.evaluate("([k,v])=>{var f=document.querySelector('.lz-dlg form');var e=f.elements[k];if(e){e.value=v;e.dispatchEvent(new Event('input',{bubbles:true}));}}", [k,v])
  await pg.evaluate("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(700)
async def close_dialog(pg):
  await pg.evaluate("()=>{var f=document.querySelector('.lz-dlg form');if(f)f.requestSubmit()}"); await pg.wait_for_timeout(400)
ONEROW="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');var t=p&&p.querySelector('.lzf-tabs,.own-tabs');if(!t)return 'no tabs';if(p.querySelector('.lzf-actions'))return 'stacked';var ys=[...t.children].filter(c=>!c.classList.contains('lzf-tab-sep')&&c.offsetParent).map(c=>Math.round(c.getBoundingClientRect().top+c.offsetHeight/2));return ys.every(y=>Math.abs(y-ys[0])<6)?'ok':'wrapped'}"
ONEROW="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');var t=p&&p.querySelector('.lzf-tabs,.own-tabs');if(!t)return 'no tabs';if(p.querySelector('.lzf-actions'))return 'stacked';var ys=[...t.children].filter(c=>!c.classList.contains('lzf-tab-sep')&&c.offsetParent).map(c=>Math.round(c.getBoundingClientRect().top+c.offsetHeight/2));return ys.every(y=>Math.abs(y-ys[0])<6)?'ok':'wrapped'}"
CARD="(r)=>{var c=[...document.querySelectorAll('[data-panel=\"kitchen\"] .kd-card')].find(x=>x.textContent.includes(r));return c?c.className+'|'+c.textContent:''}"
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      ok(f"{name} owner: App 33 is a working tile on Home", await ev("!!document.querySelector('.hl-app[data-go=\"kitchen\"]:not(.planned)')"))
      await ev(GO,"kitchen"); await pg.wait_for_timeout(1200); t=await ev(TXT,'kitchen')
      ok(f"{name} owner: Orders shows the day and the open orders with totals", 'Orders today' in t and 'Average wait' in t and 'Table 7 · waiting' in t and 'GH₵50.00' in t and 'Table 5 · collected, not paid' in t, t[:400])
      ok(f"{name} owner: tabs and buttons share one sideways line", await ev(ONEROW,'kitchen')=='ok', await ev(ONEROW,'kitchen'))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-orders.png", full_page=True)
      await ev(CLICK,'[data-panel="kitchen"] [data-kd-act="order"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      sm=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.p0.options].find(x=>/Mango/.test(x.textContent));return o&&o.value}")
      mats=await ev("()=>[...document.querySelector('.lz-dlg form').elements.p0.options].map(o=>o.textContent).join('|')")
      ok(f"{name} owner: the order form offers products with prices, not materials", 'Mango smoothie · GH₵25.00' in mats and 'Milk' not in mats, mats)
      await dialog_submit(pg,{'label':'Table 9','p0':sm,'q0':'3','note':'Less ice'})
      call=await ev(LAST,'kd_order_add'); ok(f"{name} owner: + Kitchen order sends the table, items and note", call and call[1].get('label_')=='Table 9' and call[1].get('lines_')==[{'product_id':int(sm),'qty':3}] and call[1].get('note_')=='Less ice', call)
      await ev("()=>{var r=[...document.querySelectorAll('[data-panel=\"kitchen\"] .lzf-row')].find(x=>x.textContent.includes('Table 7'));r.querySelector('[data-kd-act=\"pay\"]').click()}")
      await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: Paid shows the total and items", 'Paid: Table 7 · GH₵50.00' in d and '2 × Mango smoothie' in d, d[:200])
      await dialog_submit(pg,{'m':'momo'})
      call=await ev(LAST,'kd_pay'); ok(f"{name} owner: Paid records MoMo", call and call[1].get('method_')=='momo', call)
      await ev(CLICK,'[data-panel="kitchen"] [data-kd-act="settings"]'); await dialog_submit(pg,{'a':'8','r':'15','b':'no'})
      call=await ev(LAST,'kd_settings_save'); ok(f"{name} owner: Settings saves the colours and the beep", call and call[1]=={'amber_':8,'red_':15,'beep_':False}, call)
      await ev(CLICK,'[data-panel="kitchen"] [data-kd-tab="screen"]'); await pg.wait_for_timeout(400)
      c=await ev(CARD,'Table 7'); ok(f"{name} owner: the kitchen screen shows Table 7 in red (25 min)", 'kd-red' in c and '25 min' in c and 'Extra ice' in c, c[:200])
      c=await ev(CARD,'Esi'); ok(f"{name} owner: Esi is amber (12 min) and being prepared", 'kd-amber' in c and '12 min' in c and 'Ready' in c, c[:200])
      ok(f"{name} owner: the screen's tab row has no buttons stacked below", await ev(ONEROW,'kitchen')=='ok', await ev(ONEROW,'kitchen'))
      ok(f"{name} owner: no page errors", not errs, errs[:2]); await ctx.close()
      # Kitchen staff: screen only, no prices, big buttons, auto refresh and beep
      ctx,pg,errs=await page(b,vp,dsf,'staff',['kitchen.work'],'kitchen'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      ok(f"{name} kitchen: My Workspace shows Kitchen", await ev("!!document.querySelector('.ws-b[data-go=\"kitchen\"]')"))
      await ev(CLICK,'.ws-b[data-go="kitchen"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'kitchen')
      ok(f"{name} kitchen: opens straight on the kitchen screen with New, Preparing and Ready", 'Kitchen screen' in t and 'New' in t and 'Preparing' in t and 'Ready' in t and 'Orders today' not in t, t[:300])
      ok(f"{name} kitchen: no prices or money anywhere, no order button", 'GH₵' not in t and not await ev("!!document.querySelector('[data-kd-act=\"order\"],[data-kd-act=\"pay\"]')"), t[:300])
      if name=='desktop':
        cols=await ev("()=>[...document.querySelectorAll('.kd-col')].map(c=>Math.round(c.getBoundingClientRect().top)).join(',')")
        ok(f"{name} kitchen: on a wide screen the three columns sit side by side", len(set(cols.split(',')))==1, cols)
      await pg.screenshot(path=f"{SHOT}/{name}-kitchen-screen.png", full_page=True)
      await ev("()=>{var c=[...document.querySelectorAll('.kd-card')].find(x=>x.textContent.includes('Table 7'));c.querySelector('[data-kd-act=\"bump\"]').click()}"); await pg.wait_for_timeout(400)
      call=await ev(LAST,'kd_bump'); ok(f"{name} kitchen: one tap starts Table 7", call and call[1].get('to_')=='preparing', call)
      await ev("()=>{var c=[...document.querySelectorAll('.kd-card')].find(x=>x.textContent.includes('Esi'));c.querySelector('[data-kd-act=\"bump\"]').click()}"); await pg.wait_for_timeout(400)
      call=await ev(LAST,'kd_bump'); ok(f"{name} kitchen: one tap marks Esi ready", call and call[1].get('to_')=='ready', call)
      n0=await ev("(window.__RPC||[]).filter(x=>x[0]==='kd_context').length")
      await ev("window.__KDNEW=1"); await pg.wait_for_timeout(5600)
      n1=await ev("(window.__RPC||[]).filter(x=>x[0]==='kd_context').length")
      ok(f"{name} kitchen: the screen refreshes itself", n1>n0, [n0,n1])
      ok(f"{name} kitchen: the new walk-in order appears and beeps once", 'Walk-in' in await ev(TXT,'kitchen') and await ev("window.__kdBeeps||0")==1, await ev("window.__kdBeeps||0"))
      ok(f"{name} kitchen: no page errors", not errs, errs[:2]); await ctx.close()
      # Seller at the counter: own orders, collected, cancel own
      ctx,pg,errs=await page(b,vp,dsf,'staff',['pos.sell'],'seller'); ev=pg.evaluate
      await pg.wait_for_timeout(600); await ev(CLICK,'.ws-b[data-go="kitchen"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'kitchen')
      ok(f"{name} seller: Orders opens, without the kitchen screen or settings", 'Table 7' in t and not await ev("!!document.querySelector('[data-kd-tab=\"screen\"],[data-kd-act=\"settings\"]')"), t[:300])
      ok(f"{name} seller: no day summary for a seller", 'Orders today' not in t, t[:200])
      await ev("()=>{var r=[...document.querySelectorAll('[data-panel=\"kitchen\"] .lzf-row')].find(x=>x.textContent.includes('Table 7'));r.querySelector('[data-kd-act=\"cancel\"]').click()}")
      await dialog_submit(pg,{'r':'Customer left'})
      call=await ev(LAST,'kd_cancel'); ok(f"{name} seller: she cancels her own order with a reason", call and call[1].get('reason_')=='Customer left', call)
      ok(f"{name} seller: she cannot cancel Mana's order", not await ev("()=>{var r=[...document.querySelectorAll('[data-panel=\"kitchen\"] .lzf-row')].find(x=>x.textContent.includes('Table 5'));return !!(r&&r.querySelector('[data-kd-act=\"cancel\"]'))}"))
      await pg.screenshot(path=f"{SHOT}/{name}-seller-orders.png", full_page=True)
      ok(f"{name} seller: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
