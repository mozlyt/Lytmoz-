# Browser checks: Apps 27 Manufacturing and 28 Shop Floor. Owner on phone and desktop; a production manager
# (production.manage + purchase.manage); a confirmer (production.confirm); a worker with no grant.
# Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/manufacturing-stub.js').read()
SHOT='docs/evidence/manufacturing'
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
  if mtrole: await pg.add_init_script("window.__MFROLE='"+mtrole+"';")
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
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      for k,no in (('manufacturing',27),('shopfloor',28)):
        ok(f"{name} owner: App {no} is a working tile on Home", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      await ev(GO,"manufacturing"); await pg.wait_for_timeout(1200); t=await ev(TXT,'manufacturing')
      ok(f"{name} owner: Manufacturing opens with the count to confirm and the shortage", 'To confirm' in t and 'Confirm: 19 × Body oil 100ml (1 wasted)' in t and 'Not enough for MO-0006' in t, t[:400])
      ok(f"{name} owner: tabs and buttons share one sideways line", await ev(ONEROW,'manufacturing')=='ok', await ev(ONEROW,'manufacturing'))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-manufacturing.png", full_page=True)
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"manufacturing\"] [data-mf-act=\"confirm\"]')][0];b&&b.click()}"); await pg.wait_for_selector('.lz-dlg', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: Confirm says which materials leave the store", 'Put 19 × Body oil 100ml into stock?' in d and '2000 ml Coconut oil' in d and '20 pcs Bottle 100ml' in d, d[:300])
      await dialog_submit(pg,{})
      call=await ev(LAST,'mf_confirm'); ok(f"{name} owner: Confirm accepts the count", call and call[1].get('accept_') is True, call)
      await ev(CLICK,'[data-panel="manufacturing"] [data-mf-tab="recipes"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'manufacturing')
      ok(f"{name} owner: Recipes show what a batch uses and costs", '2000 ml Coconut oil' in t and 'GH₵150.00' in t and 'GH₵7.50' in t, t[:300])
      await ev(CLICK,'[data-panel="manufacturing"] [data-mf-tab="materials"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'manufacturing')
      ok(f"{name} owner: Materials show units and what is in the store", 'Lavender oil' in t and 'counted in ml' in t and '120 ml' in t, t[:300])
      await ev(CLICK,'[data-panel="manufacturing"] [data-mf-act="material"]'); await dialog_submit(pg,{'code':'SHEA','name':'Shea butter','unit':'g','cost':'0.03','low':'500'})
      call=await ev(LAST,'mf_material_save'); ok(f"{name} owner: + Material adds shea butter counted in grams", call and call[1].get('unit_')=='g' and call[1].get('code_')=='SHEA' and abs(call[1].get('cost_')-0.03)<1e-9, call)
      await ev(CLICK,'[data-panel="manufacturing"] [data-mf-tab="orders"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'manufacturing')
      ok(f"{name} owner: Orders list every order with its status", all(x in t for x in ('MO-0001','MO-0002','MO-0003','MO-0004','MO-0005','MO-0006','in stock','cancelled','paused','GH₵7.89')), t[:400])
      ok(f"{name} owner: no page errors", not errs, errs[:2]); await ctx.close()
      # Manager Mana: plans, changes a recipe, orders missing materials
      ctx,pg,errs=await page(b,vp,dsf,'staff',['production.manage','purchase.manage','inventory.manage'],'manager'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      ok(f"{name} manager: My Workspace shows Manufacturing and Shop Floor", await ev("!!document.querySelector('.ws-b[data-go=\"manufacturing\"]')&&!!document.querySelector('.ws-b[data-go=\"shopfloor\"]')"))
      await ev(CLICK,'.ws-b[data-go="manufacturing"]'); await pg.wait_for_timeout(1200)
      ok(f"{name} manager: she cannot confirm (no confirm permission)", not await ev("!!document.querySelector('[data-panel=\"manufacturing\"] [data-mf-act=\"confirm\"]')"))
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"manufacturing\"] [data-mf-act=\"buy\"]')][0];b&&b.click()}"); await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG)
      ok(f"{name} manager: Order what is missing lists the shortages", '20 pcs Bottle 100ml' in d and '30 ml Lavender oil' in d, d[:300])
      await dialog_submit(pg,{})
      call=await ev(LAST,'pu_order_save'); ls=call and call[1].get('lines_') or []
      ok(f"{name} manager: it drafts one purchase order with the missing amounts at cost", len(ls)==2 and sorted(l['qty'] for l in ls)==[20,30] and call[1].get('note_')=='For MO-0006', call)
      await ev(CLICK,'[data-panel="manufacturing"] [data-mf-act="order"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      kw=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.to.options].find(x=>/Kwesi/.test(x.textContent));return o&&o.value}")
      await dialog_submit(pg,{'batches':'2','to':kw,'note':'Lavender scent only'})
      call=await ev(LAST,'mf_order_save'); ok(f"{name} manager: + Production order plans 2 batches for Kwesi", call and call[1].get('batches_')==2 and call[1].get('assigned_to_')==kw and kw, call)
      await ev(CLICK,'[data-panel="manufacturing"] [data-mf-tab="recipes"]'); await pg.wait_for_timeout(300)
      await ev(CLICK,'[data-panel="manufacturing"] [data-mf-act="recipe"][data-product]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      await dialog_submit(pg,{'out':'25','q0':'2400'})
      call=await ev(LAST,'mf_recipe_save'); ls=call and call[1].get('lines_') or []
      ok(f"{name} manager: Change recipe keeps the other lines and saves the new amounts", call and call[1].get('output_qty_')==25 and len(ls)==3 and 2400 in [l['qty'] for l in ls], call)
      await pg.screenshot(path=f"{SHOT}/{name}-manager-manufacturing.png", full_page=True)
      ok(f"{name} manager: no page errors", not errs, errs[:2]); await ctx.close()
      # Confirmer Abla: sends back
      ctx,pg,errs=await page(b,vp,dsf,'staff',['production.confirm'],'confirmer'); ev=pg.evaluate
      await pg.wait_for_timeout(600); await ev(CLICK,'.ws-b[data-go="manufacturing"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'manufacturing')
      ok(f"{name} confirmer: she sees the count to confirm and cannot plan", 'Confirm: 19 × Body oil 100ml' in t and not await ev("!!document.querySelector('[data-panel=\"manufacturing\"] [data-mf-act=\"order\"],[data-panel=\"manufacturing\"] [data-mf-act=\"recipe\"]')"), t[:300])
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"manufacturing\"] [data-mf-act=\"sendback\"]')][0];b&&b.click()}"); await dialog_submit(pg,{'n':'Recount the cracked bottles'})
      call=await ev(LAST,'mf_confirm'); ok(f"{name} confirmer: Send back goes with her reason", call and call[1].get('accept_') is False and 'cracked' in call[1].get('note_',''), call)
      ok(f"{name} confirmer: no page errors", not errs, errs[:2]); await ctx.close()
      # Worker Kwesi: Shop Floor
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'worker'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      ok(f"{name} worker: every staff member has Shop Floor, but not Manufacturing", await ev("!!document.querySelector('.ws-b[data-go=\"shopfloor\"]')&&!document.querySelector('.ws-b[data-go=\"manufacturing\"]')"))
      await ev(CLICK,'.ws-b[data-go="shopfloor"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'shopfloor')
      ok(f"{name} worker: My production shows what to make, what is paused, and what waits for the count", 'To make' in t and 'MO-0003' in t and 'paused' in t and 'Waiting for the count' in t and '19 × Body oil' in t and 'The floor' not in t, t[:400])
      ok(f"{name} worker: each order says what he needs", 'You need: 20 pcs Bottle 100ml · 2000 ml Coconut oil · 50 ml Lavender oil' in t, t[:400])
      await pg.screenshot(path=f"{SHOT}/{name}-worker-shopfloor.png", full_page=True)
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"shopfloor\"] [data-mf-act=\"start\"]')][0];b&&b.click()}"); await pg.wait_for_timeout(400)
      call=await ev(LAST,'mf_act'); ok(f"{name} worker: Start starts his order in one tap", call and call[1].get('act_')=='start', call)
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"shopfloor\"] [data-mf-act=\"resume\"]')][0];b&&b.click()}"); await pg.wait_for_timeout(400)
      call=await ev(LAST,'mf_act'); ok(f"{name} worker: Resume picks up the paused one", call and call[1].get('act_')=='resume', call)
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"shopfloor\"] [data-mf-act=\"finish\"]')][0];b&&b.click()}"); await dialog_submit(pg,{'good':'18','waste':'2','n':'Two spilled'})
      call=await ev(LAST,'mf_act'); ok(f"{name} worker: Finish sends the good and wasted counts", call and call[1].get('act_')=='finish' and call[1].get('good_')==18 and call[1].get('waste_')==2, call)
      ok(f"{name} worker: no page errors", not errs, errs[:2]); await ctx.close()
      # Point of Sale: materials are not offered for sale
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"pos"); await pg.wait_for_timeout(1200)
      await ev("()=>{var b=document.querySelector('[data-panel=\"pos\"] [data-sm-act=\"sale\"]');b&&b.click()}"); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      opts=await ev("()=>[...document.querySelector('.lz-dlg form').elements.product.options].map(o=>o.textContent).join('|')")
      ok(f"{name} POS: the sale list has body oil but no materials", 'Body oil' in opts and 'Coconut' not in opts and 'Bottle' not in opts, opts)
      ok(f"{name} POS: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
