# Browser checks: App 29 Purchase and App 30 Barcode. Owner on phone and desktop; a buyer (purchase.manage +
# inventory.manage); an approver (purchase.approve); a seller (pos.sell) who scans to sell.
# Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/purchase-barcode-stub.js').read()
SHOT='docs/evidence/purchase-barcode'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
DLG="()=>{var d=document.querySelector('.lz-dlg');return d?d.innerText:''}"
async def page(b, vp, dsf, role=None, perms=None, pbrole=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if pbrole: await pg.add_init_script("window.__PBROLE='"+pbrole+"';")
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
      for k,no in (('purchase',29),('barcode',30)):
        ok(f"{name} owner: App {no} is a working tile on Home", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      await ev(GO,"purchase"); await pg.wait_for_timeout(1200); t=await ev(TXT,'purchase')
      ok(f"{name} owner: Purchase opens on Overview with what waits", 'Waiting for approval' in t and 'To receive' in t and 'Approve PO-0005' in t and 'Delivery late: PO-0006' in t, t[:300])
      ok(f"{name} owner: tabs and buttons share one sideways line", await ev(ONEROW,'purchase')=='ok' and 'Approval limit: GH₵5,000' in t, await ev(ONEROW,'purchase'))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-purchase.png", full_page=True)
      await ev(CLICK,'[data-panel="purchase"] [data-pu-act="approve"]'); await dialog_submit(pg,{})
      call=await ev(LAST,'pu_set'); ok(f"{name} owner: Approve sends the approval", call and call[1].get('status_')=='approved', call)
      await ev(CLICK,'[data-panel="purchase"] [data-pu-act="limit"]'); await dialog_submit(pg,{'lim':'8000'})
      call=await ev(LAST,'pu_settings_save'); ok(f"{name} owner: the owner changes the approval limit", call and call[1].get('owner_above_')==8000, call)
      await ev(CLICK,'[data-panel="purchase"] [data-pu-tab="orders"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'purchase')
      ok(f"{name} owner: Orders lists every order with status and total", all(x in t for x in ('PO-0001','PO-0002','PO-0005','PO-0006','paid','cancelled','GH₵1,080.00')), t[:300])
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"purchase\"] [data-pu-act=\"view\"]')].find(x=>x.closest('tr,.lzf-row')&&x.closest('tr,.lzf-row').textContent.includes('PO-0001'));b&&b.click()}"); await pg.wait_for_selector('.lz-dlg', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: Details shows lines, received counts and the approver", 'Transport' in d and 'received 100' in d and 'Approved by Abla' in d, d[:300])
      await close_dialog(pg)
      await ev(CLICK,'[data-panel="purchase"] [data-pu-tab="suppliers"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'purchase')
      ok(f"{name} owner: Suppliers shows what was paid to each", 'Kumasi Soap Makers' in t and 'GH₵1,080.00' in t, t[:300])
      # Barcode as owner
      await ev(GO,"barcode"); await pg.wait_for_timeout(1000)
      ok(f"{name} owner: Barcode tabs and the camera button share one line", await ev(ONEROW,'barcode')=='ok', await ev(ONEROW,'barcode'))
      await ev("()=>{var i=document.getElementById('bc-code');i.value='6001234567890';i.form.requestSubmit()}"); await pg.wait_for_timeout(600); t=await ev(TXT,'barcode')
      ok(f"{name} owner: a scanned barcode finds the product with stock and cost", 'Black soap' in t and 'cost GH₵7.50' in t and 'in the store' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-barcode.png", full_page=True)
      await ev(CLICK,'[data-panel="barcode"] [data-bc-act="stock-in"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG)
      sel=await ev("()=>{var f=document.querySelector('.lz-dlg form');return f.elements.product&&f.elements.product.selectedOptions[0].textContent}")
      ok(f"{name} owner: Stock in opens the Inventory step for that product", 'Stock in' in d and sel and 'Black soap' in sel, [d[:120], sel])
      await ev("()=>{var c=[...document.querySelectorAll('.lz-dlg button')].find(b=>/cancel|close/i.test(b.textContent));c&&c.click()}"); await pg.wait_for_timeout(400)
      await ev("()=>{var i=document.getElementById('bc-code');i.value='999';i.form.requestSubmit()}"); await pg.wait_for_timeout(500); t=await ev(TXT,'barcode')
      ok(f"{name} owner: an unknown code offers to give it to a product", 'No product has the code "999"' in t and await ev("!!document.querySelector('[data-bc-act=\"assign\"]')"), t[:200])
      await ev(CLICK,'[data-panel="barcode"] [data-bc-act="assign"]'); await dialog_submit(pg,{})
      call=await ev(LAST,'bc_set'); ok(f"{name} owner: the new barcode is saved on a product without one", call and call[1].get('barcode_')=='999', call)
      await ev(CLICK,'[data-panel="barcode"] [data-bc-tab="labels"]'); await pg.wait_for_timeout(300)
      ok(f"{name} owner: Labels tab keeps its buttons in the tab line", await ev(ONEROW,'barcode')=='ok', await ev(ONEROW,'barcode'))
      await ev(CLICK,'[data-panel="barcode"] [data-bc-act="all"]'); await ev(CLICK,'[data-panel="barcode"] [data-bc-act="more"]'); await pg.wait_for_timeout(200)
      await ev("()=>{window.print=function(){window.__printed=document.querySelectorAll('#bc-print .bc-label').length+':'+document.querySelectorAll('#bc-print svg rect').length}}")
      await ev(CLICK,'[data-panel="barcode"] [data-bc-act="print"]'); await pg.wait_for_timeout(300)
      pr=await ev("window.__printed||''"); ok(f"{name} owner: Print makes a sheet of 3 labels with real barcodes", pr.startswith('3:') and int(pr.split(':')[1])>60, pr)
      ok(f"{name} owner: no page errors", not errs, errs[:2]); await ctx.close()
      # Buyer Mana: drafts an order, receives the late one; cannot approve
      ctx,pg,errs=await page(b,vp,dsf,'staff',['purchase.manage','inventory.manage'],'buyer'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      ok(f"{name} buyer: My Workspace shows Purchase and Barcode", await ev("!!document.querySelector('.ws-b[data-go=\"purchase\"]')&&!!document.querySelector('.ws-b[data-go=\"barcode\"]')"))
      await ev(CLICK,'.ws-b[data-go="purchase"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'purchase')
      ok(f"{name} buyer: she sees the late delivery but no approve button and no limit setting", 'Delivery late: PO-0006' in t and not await ev("!!document.querySelector('[data-panel=\"purchase\"] [data-pu-act=\"approve\"],[data-panel=\"purchase\"] [data-pu-act=\"limit\"]')"), t[:300])
      await ev(CLICK,'[data-panel="purchase"] [data-pu-act="order"]'); await dialog_submit(pg,{'p0':'5','q0':'50','c0':'7.5','d1':'Transport','q1':'1','c1':'40','note':'For Kumasi stall'})
      call=await ev(LAST,'pu_order_save'); ls=call and call[1].get('lines_') or []
      ok(f"{name} buyer: + Order saves a stock line and a transport line", len(ls)==2 and ls[0]['product_id']=='5' and ls[0]['qty']==50 and ls[1]['description']=='Transport' and ls[1]['product_id'] is None, call)
      await ev(CLICK,'[data-panel="purchase"] [data-pu-act="receive"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG)
      ok(f"{name} buyer: Receive lists what is still to come", 'Printed labels' in d and '2 still to come' in d, d[:200])
      await dialog_submit(pg,{})
      call=await ev(LAST,'pu_receive'); ok(f"{name} buyer: receiving sends each line with its quantity", call and call[1].get('items_')[0]['qty']==2, call)
      await ev(CLICK,'[data-panel="purchase"] [data-pu-act="supplier"]'); await dialog_submit(pg,{'name':'Accra Packaging','phone':'0240000200','pay':'MoMo 0240000200','sup':'Bottles, labels'})
      call=await ev(LAST,'pu_supplier_save'); ok(f"{name} buyer: + Supplier saves the supplier", call and call[1].get('name_')=='Accra Packaging' and call[1].get('pay_to_')=='MoMo 0240000200', call)
      await pg.screenshot(path=f"{SHOT}/{name}-buyer-purchase.png", full_page=True)
      ok(f"{name} buyer: no page errors", not errs, errs[:2]); await ctx.close()
      # Approver Abla
      ctx,pg,errs=await page(b,vp,dsf,'staff',['purchase.approve','finance.view'],'approver'); ev=pg.evaluate
      await pg.wait_for_timeout(600); await ev(CLICK,'.ws-b[data-go="purchase"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'purchase')
      ok(f"{name} approver: she is asked to approve PO-0005, with no + Order", 'Approve PO-0005' in t and not await ev("!!document.querySelector('[data-panel=\"purchase\"] [data-pu-act=\"order\"]')"), t[:300])
      await ev(CLICK,'[data-panel="purchase"] [data-pu-act="sendback"]'); await dialog_submit(pg,{'n':'Get a second quote first'})
      call=await ev(LAST,'pu_set'); ok(f"{name} approver: Send back goes to draft with her reason", call and call[1].get('status_')=='draft' and 'second quote' in call[1].get('note_',''), call)
      ok(f"{name} approver: no page errors", not errs, errs[:2]); await ctx.close()
      # Seller Sena: scans and sells; no Purchase, no costs
      ctx,pg,errs=await page(b,vp,dsf,'staff',['pos.sell'],'seller'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      ok(f"{name} seller: My Workspace shows Barcode, not Purchase", await ev("!!document.querySelector('.ws-b[data-go=\"barcode\"]')&&!document.querySelector('.ws-b[data-go=\"purchase\"]')"))
      await ev(CLICK,'.ws-b[data-go="barcode"]'); await pg.wait_for_timeout(1000)
      await ev("()=>{var i=document.getElementById('bc-code');i.value='6001234567890';i.form.requestSubmit()}"); await pg.wait_for_timeout(600); t=await ev(TXT,'barcode')
      ok(f"{name} seller: she sees price and her own stock, not cost or store totals", 'Black soap' in t and '97 with you' in t and 'cost' not in t.split('Black soap')[1][:120] and 'in the store' not in t, t[:300])
      ok(f"{name} seller: she can sell but not change barcodes or count", await ev("!!document.querySelector('[data-bc-act=\"sale\"]')&&!document.querySelector('[data-bc-act=\"set\"],[data-bc-act=\"count\"],[data-bc-act=\"stock-in\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-seller-barcode.png", full_page=True)
      await ev(CLICK,'[data-panel="barcode"] [data-bc-act="sale"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      sel=await ev("()=>{var f=document.querySelector('.lz-dlg form');return f.elements.product&&f.elements.product.selectedOptions[0].textContent}")
      ok(f"{name} seller: Sell opens the sale step on the scanned product", sel and 'Black soap' in sel, sel)
      await dialog_submit(pg,{'qty':'2'})
      call=await ev(LAST,'pos_sale_add'); ok(f"{name} seller: the sale is recorded for that product", call and call[1].get('product_')==5 and call[1].get('qty_')==2, call)
      ok(f"{name} seller: she has no Labels tab", not await ev("!!document.querySelector('[data-panel=\"barcode\"] [data-bc-tab=\"labels\"]')"))
      ok(f"{name} seller: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
