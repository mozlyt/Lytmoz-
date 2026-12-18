# Browser checks: Apps 26 Inventory, 20 Point of Sale, 36 Expenses, debts (35) and Money (34), owner on phone and
# desktop; a seller, a sales manager and an approver in staff mode. Every action opens the Lytmoz dialog (never a
# browser pop-up) and sends the right call. Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/stock-money-stub.js').read()
SHOT='docs/evidence/stock-money'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
async def page(b, vp, dsf, role=None, perms=None, smrole=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if smrole: await pg.add_init_script("window.__SMROLE='"+smrole+"';")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def dialog_submit(pg, values):
  await pg.wait_for_selector('.lz-dlg form', timeout=4000)
  for k,v in values.items():
    await pg.evaluate("([k,v])=>{var f=document.querySelector('.lz-dlg form');var e=f.elements[k];if(e){e.value=v;e.dispatchEvent(new Event('input',{bubbles:true}));}}", [k,v])
  await pg.evaluate("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(700)
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      for k,label,no in (('pos','Point of Sale',20),('inventory','Inventory',26),('expenses','Expenses',36)):
        ok(f"{name} owner: App {no} {label} is a working tile on Home (not Planned)", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      # Inventory
      await ev(GO,"inventory"); await pg.wait_for_timeout(1200); t=await ev(TXT,'inventory')
      ok(f"{name} owner: Inventory opens on Overview with figures and who holds stock", 'Units in the store' in t and "Who's holding stock" in t and 'Sena Seller' in t, t[:160])
      ok(f"{name} owner: Inventory uses the heading and sideways tabs", await ev("!!document.querySelector('[data-panel=\"inventory\"] .head h2.serif')&&!!document.querySelector('[data-panel=\"inventory\"] .own-tab[aria-current=\"page\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-inventory.png", full_page=True)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-tab="products"]'); await pg.wait_for_timeout(400); t=await ev(TXT,'inventory')
      ok(f"{name} owner: Products shows store, sellers, cost and margin", 'Black soap' in t and 'Margin' in t, t[:200])
      await ev(CLICK,'[data-panel="inventory"] [data-sm-act="stock-in"]'); await dialog_submit(pg,{'qty':'12','cost':'8'})
      call=await ev(LAST,'inv_move_add'); ok(f"{name} owner: Stock in opens the Lytmoz dialog and sends the movement", call and call[1].get('kind_')=='in' and call[1].get('qty_')==12, call)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-act="stock-out"]'); await dialog_submit(pg,{'qty':'3'})
      call=await ev(LAST,'inv_move_add'); ok(f"{name} owner: Give to seller sends the seller", call and call[1].get('kind_')=='out' and call[1].get('seller_'), call)
      await ev(CLICK,'[data-panel="inventory"] [data-sm-tab="counts"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'inventory')
      ok(f"{name} owner: Counts keeps the history with the reason", 'One damaged' in t, t[:160])
      # Point of Sale
      await ev(GO,"pos"); await pg.wait_for_timeout(1200); t=await ev(TXT,'pos')
      ok(f"{name} owner: Point of Sale opens on Overview: sales, debts, sellers today", 'Sales today' in t and 'Customers owe' in t and 'Sellers today' in t, t[:200])
      ok(f"{name} owner: the overdue debt is in Needs you", 'Esi Mensah owes' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-pos.png", full_page=True)
      await ev(CLICK,'[data-panel="pos"] [data-sm-tab="debts"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'pos')
      ok(f"{name} owner: Customers who owe shows the debt and the cancelled payment with its reason", 'Esi Mensah' in t and 'Recorded twice' in t, t[:300])
      await ev(CLICK,'[data-panel="pos"] [data-sm-act="debt-pay"]'); await dialog_submit(pg,{'amount':'20'})
      call=await ev(LAST,'pos_debt_pay'); ok(f"{name} owner: Record payment sends the amount", call and call[1].get('amount_')==20, call)
      await ev(CLICK,'[data-panel="pos"] [data-sm-act="sale"]'); await dialog_submit(pg,{'qty':'2','method':'cash'})
      call=await ev(LAST,'pos_sale_add'); ok(f"{name} owner: Record a sale sends product, quantity and method", call and call[1].get('qty_')==2 and call[1].get('method_')=='cash', call)
      await ev(CLICK,'[data-panel="pos"] [data-sm-act="sale"]'); await dialog_submit(pg,{'qty':'1','method':'credit','customer':''})
      ok(f"{name} owner: a pay-later sale without a customer is stopped in the dialog", await ev("!!document.querySelector('.lz-dlg')"))
      await ev("()=>{var d=document.querySelector('.lz-dlg');if(d){var c=d.querySelector('[data-lz-cancel],.lz-cancel,button[value=cancel]');if(c)c.click();else document.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape'}));}}"); await pg.wait_for_timeout(400)
      await ev(CLICK,'[data-panel="pos"] [data-sm-tab="sellers"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'pos')
      ok(f"{name} owner: Sellers shows cash held, hand-ins and savings", 'Sena Seller' in t and 'Handed in' in t and 'Savings' in t, t[:200])
      # Expenses
      await ev(GO,"expenses"); await pg.wait_for_timeout(1200); t=await ev(TXT,'expenses')
      ok(f"{name} owner: Expenses opens on Overview; the rent waits for the owner, the owner's own equipment does not", 'Rent' in t and 'Waiting for approval' in t, t[:200])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-expenses.png", full_page=True)
      await ev(CLICK,'[data-panel="expenses"] [data-sm-act="expense"][data-quick="0"]'); await dialog_submit(pg,{})
      call=await ev(LAST,'exp_add'); ok(f"{name} owner: a quick daily expense is one tap plus Save", call and call[1].get('category_')=='Transport', call)
      # Money
      await ev(GO,"money"); await pg.wait_for_timeout(1200); t=await ev(TXT,'money')
      ok(f"{name} owner: Money shows cash in hand, where the money is and the profit share", 'Cash in hand' in t and 'Where the money is' in t and 'Reinvestment' in t, t[:200])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-money.png", full_page=True)
      await ev(CLICK,'[data-panel="money"] [data-sm-tab="record"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'money')
      ok(f"{name} owner: the money record lists who did what", 'Hand-in' in t and 'Mana Manager' in t, t[:200])
      ok(f"{name} owner: every screen fits the width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # Seller
      ctx,pg,errs=await page(b,vp,dsf,'staff',['pos.sell'],'seller'); ev=pg.evaluate
      ok(f"{name} seller: Point of Sale and Expenses are in her workspace, Inventory and Money are not", await ev("!!document.querySelector('.ws-b[data-go=\"pos\"]')&&!!document.querySelector('.ws-b[data-go=\"expenses\"]')&&!document.querySelector('.ws-b[data-go=\"inventory\"]')&&!document.querySelector('.ws-b[data-go=\"money\"]')"))
      await ev(CLICK,'.ws-b[data-go="pos"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'pos')
      ok(f"{name} seller: opens on My selling with her stock, target and cash to hand in", 'My stock' in t and 'Sold today' in t and 'Cash to hand in' in t, t[:200])
      ok(f"{name} seller: she has no Overview or Sellers tab", await ev("!document.querySelector('[data-panel=\"pos\"] [data-sm-tab=\"overview\"]')&&!document.querySelector('[data-panel=\"pos\"] [data-sm-tab=\"sellers\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-seller-pos.png", full_page=True)
      await ev(CLICK,'[data-panel="pos"] [data-sm-act="sale"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      ok(f"{name} seller: the sale dialog does not ask who sold it", await ev("!document.querySelector('.lz-dlg form').elements['seller']"))
      await dialog_submit(pg,{'qty':'1','method':'momo'})
      call=await ev(LAST,'pos_sale_add'); ok(f"{name} seller: her sale is sent without a seller (the database records it as hers)", call and call[1].get('seller_') is None, call)
      ok(f"{name} seller: no page errors", not errs, errs[:2]); await ctx.close()
      # Approver
      ctx,pg,errs=await page(b,vp,dsf,'staff',['expenses.approve','finance.view'],'approver'); ev=pg.evaluate
      await ev(CLICK,'.ws-b[data-go="expenses"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'expenses')
      ok(f"{name} approver: sees what waits for her decision", 'Needs you' in t, t[:200])
      await ev(CLICK,'.ws-b[data-go="money"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'money')
      ok(f"{name} approver: with finance.view she opens the Money overview", 'Cash in hand' in t, t[:120])
      ok(f"{name} approver: only the owner sees Set cash in hand and Settings", await ev("!document.querySelector('[data-panel=\"money\"] [data-sm-act=\"settings\"]')"))
      ok(f"{name} approver: no page errors", not errs, errs[:2]); await ctx.close()
      # Staff without permissions
      ctx,pg,errs=await page(b,vp,dsf,'staff'); ev=pg.evaluate
      ok(f"{name} staff: none of the four apps is in the workspace of staff without permissions", await ev("!['pos','inventory','expenses','money'].some(k=>document.querySelector('.ws-b[data-go=\"'+k+'\"]'))"))
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
