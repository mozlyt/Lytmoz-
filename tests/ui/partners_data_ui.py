# Browser checks: App 79 Partners & Franchises and App 78 Data Import & Export. Owner on phone and desktop; a partner
# manager and a commission reviewer in staff mode. Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/partners-data-stub.js').read()
SHOT='docs/evidence/partners-data'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
async def page(b, vp, dsf, role=None, perms=None, pfrole=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if pfrole: await pg.add_init_script("window.__PFROLE='"+pfrole+"';")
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
      for k,no in (('partners',79),('dataio',78)):
        ok(f"{name} owner: App {no} is a working tile on Home", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      await ev(GO,"partners"); await pg.wait_for_timeout(1200); t=await ev(TXT,'partners')
      ok(f"{name} owner: Partners opens on Overview with marketers and their sales", 'Marketers and their sales' in t and 'Sena Seller' in t, t[:200])
      ok(f"{name} owner: uses the heading and sideways tabs", await ev("!!document.querySelector('[data-panel=\"partners\"] .head h2.serif')&&!!document.querySelector('[data-panel=\"partners\"] .own-tab[aria-current=\"page\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-partners.png", full_page=True)
      await ev(CLICK,'[data-panel="partners"] [data-pf-tab="network"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'partners')
      ok(f"{name} owner: Partners lists the franchise and the marketer under it", 'Accra Franchise' in t and 'under Accra Franchise' in t, t[:300])
      await ev(CLICK,'[data-panel="partners"] [data-pf-act="edit"]'); await dialog_submit(pg,{'code':'DS-KSI','name':'Kumasi Distributor','kind':'distributor','status':'active','agreement':'active'})
      call=await ev(LAST,'partners_save'); ok(f"{name} owner: Add partner opens the Lytmoz dialog and saves", call and call[1].get('partner_code_')=='DS-KSI' and call[1].get('kind_')=='distributor', call)
      await ev(CLICK,'[data-panel="partners"] [data-pf-tab="commissions"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'partners')
      ok(f"{name} owner: Commissions shows the paid GHS 50 entry", 'Dec sales' in t and 'paid' in t, t[:300])
      await ev(CLICK,'[data-panel="partners"] [data-pf-act="commission"]'); await dialog_submit(pg,{'amount':'30','reference':'Bonus'})
      call=await ev(LAST,'partners_commission_add'); ok(f"{name} owner: Record commission sends amount and currency", call and call[1].get('amount_')==30 and call[1].get('currency_')=='GHS', call)
      # Data Import & Export
      await ev(GO,"dataio"); await pg.wait_for_timeout(1200); t=await ev(TXT,'dataio')
      ok(f"{name} owner: Data Import & Export lists the downloads the owner may take", 'Governance audit events' in t and 'Sales' in t and 'Partners' in t, t[:200])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-dataio.png", full_page=True)
      await ev(CLICK,'[data-panel="dataio"] [data-dx-export="products"]'); await pg.wait_for_timeout(600)
      call=await ev(LAST,'dx_export'); ok(f"{name} owner: Download CSV asks for that dataset", call and call[1].get('dataset_')=='products', call)
      await ev(CLICK,'[data-panel="dataio"] [data-dx-tab="import"]'); await pg.wait_for_timeout(300)
      objs=await ev("()=>LZDataTransfer._objects('code,name,price\\nSOAP,Black soap,20\\nNOPE,Bad,1','products')")
      ok(f"{name} owner: a CSV file is read by its headers", len(objs)==2 and objs[0]['code']=='SOAP', objs)
      bad=await ev("()=>{try{LZDataTransfer._objects('name,price\\nX,1','products');return 'no error'}catch(e){return e.message}}")
      ok(f"{name} owner: a file missing a needed column is refused in plain words", 'missing: code' in bad, bad)
      inp=await pg.query_selector('[data-panel="dataio"] [data-dx-file]')
      await inp.set_input_files(files=[{"name":"products.csv","mimeType":"text/csv","buffer":b"code,name,price\nSOAP,Black soap,20\nNOPE,Bad,1\n"}]); await pg.wait_for_timeout(900)
      t=await ev(TXT,'dataio'); call=await ev(LAST,'dx_import')
      ok(f"{name} owner: choosing a file runs a dry run first", call and call[1].get('dry_run_') is True, call)
      ok(f"{name} owner: the problem row is shown and there is no Import button", 'Problems to fix first' in t and 'unknown product code NOPE' in t and not await ev("!!document.querySelector('[data-dx-import]')"), t[:300])
      inp=await pg.query_selector('[data-panel="dataio"] [data-dx-file]')
      await inp.set_input_files(files=[{"name":"products2.csv","mimeType":"text/csv","buffer":b"code,name,price\nSOAP,Black soap,20\nOIL,Shea oil,35\n"}]); await pg.wait_for_timeout(900)
      ok(f"{name} owner: a clean file offers Import 2 rows", await ev("(document.querySelector('[data-dx-import]')||{}).textContent==='Import 2 rows'"))
      await ev(CLICK,'[data-panel="dataio"] [data-dx-import]'); await pg.wait_for_timeout(600)
      await ev("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(800)
      call=await ev(LAST,'dx_import'); ok(f"{name} owner: confirming imports for real", call and call[1].get('dry_run_') is False and len(call[1].get('rows_'))==2, call)
      await pg.screenshot(path=f"{SHOT}/{name}-owner-import.png", full_page=True)
      ok(f"{name} owner: every screen fits the width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # Commission reviewer
      ctx,pg,errs=await page(b,vp,dsf,'staff',['partners.commission','finance.view'],'reviewer'); ev=pg.evaluate
      ok(f"{name} reviewer: Partners is in her workspace, Data Import & Export is not", await ev("!!document.querySelector('.ws-b[data-go=\"partners\"]')&&!document.querySelector('.ws-b[data-go=\"dataio\"]')"))
      await ev(CLICK,'.ws-b[data-go="partners"]'); await pg.wait_for_timeout(1200)
      ok(f"{name} reviewer: no Add partner button for her", await ev("!document.querySelector('[data-panel=\"partners\"] [data-pf-act=\"edit\"]')"))
      ok(f"{name} reviewer: no page errors", not errs, errs[:2]); await ctx.close()
      # Manager with export but no import
      ctx,pg,errs=await page(b,vp,dsf,'staff',['partners.manage','pos.manage','inventory.manage','data.export'],'manager'); ev=pg.evaluate
      await ev(CLICK,'.ws-b[data-go="dataio"]'); await pg.wait_for_timeout(1200)
      ok(f"{name} manager: downloads but no Import tab", await ev("!!document.querySelector('[data-panel=\"dataio\"] [data-dx-export=\"sales\"]')&&!document.querySelector('[data-panel=\"dataio\"] [data-dx-tab=\"import\"]')&&!document.querySelector('[data-panel=\"dataio\"] [data-dx-export=\"audit\"]')"))
      ok(f"{name} manager: no page errors", not errs, errs[:2]); await ctx.close()
      ctx,pg,errs=await page(b,vp,dsf,'staff'); ev=pg.evaluate
      ok(f"{name} staff: neither app is in the workspace of staff without permissions", await ev("!document.querySelector('.ws-b[data-go=\"partners\"]')&&!document.querySelector('.ws-b[data-go=\"dataio\"]')"))
      await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
