# Stage 3 (PR #122): governance section dashboards. Owner and staff, phone and desktop, against stubbed data.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()
SHOT='docs/evidence/governance-sections'
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
COGO="(k)=>{var b=document.createElement('button');b.dataset.coGo=k;b.hidden=true;document.getElementById('co-view').appendChild(b);b.click();b.remove();}"
TXT="()=>(document.getElementById('co-view')||{}).innerText||''"
async def page(b, vp, dsf, role=None, pre=''):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if pre: await pg.add_init_script(pre)
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"co:gov"); await pg.wait_for_timeout(1200); t=await ev(TXT)
      ok(name+" owner: overview lists the nine sections", await ev("document.querySelectorAll('#co-view .gs-grid .gs-card').length")==9, t[:80].replace('\n',' | '))
      ok(name+" owner: section card shows offices and filled", 'Executives' in t and '1 office · 1 filled' in t)
      ok(name+" owner: unclassified items listed (2 positions, 2 departments)", '2 positions and 2 departments' in t, t[t.find('Not yet'):t.find('Not yet')+120].replace('\n',' | '))
      ok(name+" owner: structure log shows the earlier change with its reason", 'CEO is the executive office' in t and 'Chief Executive Officer' in t)
      await pg.screenshot(path=f"{SHOT}/gs-{name}-overview.png", full_page=True)
      # open a section
      await pg.click("[data-co-go='gs-executives']"); await pg.wait_for_timeout(900); t=await ev(TXT)
      c=await ev("__RPC.filter(c=>c[0]==='gs_section').map(c=>c[1])")
      ok(name+" owner: Executives opens through gs_section(key_)", c and c[-1]=={'key_':'executives'}, json.dumps(c[-1:]))
      ok(name+" owner: Executives shows the CEO, holder and duties", 'Chief Executive Officer' in t and 'Kofi Boateng' in t, t[:200].replace('\n',' | '))
      ok(name+" owner: level range is named", 'Executive Management' in t)
      ok(name+" owner: links to the existing CEO and Executive screens", await ev("!!document.querySelector('#co-view [data-co-go=\"ceo\"]') && !!document.querySelector('#co-view [data-co-go=\"exec\"]')"))
      await pg.click("#co-view details summary"); await pg.wait_for_timeout(200); t=await ev(TXT)
      ok(name+" owner: duties, authority and permissions shown", 'Run daily operations' in t and 'Approves spending' in t and 'See finance figures' in t)
      await pg.screenshot(path=f"{SHOT}/gs-{name}-executives.png", full_page=True)
      # management: department + team + acting
      await ev(COGO,"gs-management"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" owner: Management shows Tech with its head and team, acting holder marked", 'Tech' in t and 'Web' in t and 'Acting' in t and '(acting)' in t)
      ok(name+" owner: tiles count offices, filled, vacant, departments, teams", await ev("[...document.querySelectorAll('#co-view .tile .v')].map(e=>e.textContent).join(',')")=='1,1,0,1,1')
      # founder
      await ev(COGO,"gs-founder"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" owner: Founder names the owner and links to Owner screens", 'Mensah Augustus' in t and await ev("!!document.querySelector('#co-view [data-go=\"owner:succession\"]')"))
      await pg.screenshot(path=f"{SHOT}/gs-{name}-founder.png", full_page=True)
      # classify flow
      await ev(COGO,"gov"); await pg.wait_for_timeout(900)
      await pg.click("[data-gs-classify='position:6']"); await pg.wait_for_timeout(400)
      opts=await ev("[...document.querySelectorAll('.lz-dlg select[name=section] option')].map(o=>o.value)")
      ok(name+" owner: a level 5 position is offered only level-5 sections", opts==['','administration','workforce'], json.dumps(opts))
      await pg.screenshot(path=f"{SHOT}/gs-{name}-classify-dialog.png", full_page=False)
      await pg.click(".lz-dlg [data-lz-ok]"); await pg.wait_for_timeout(300)
      ok(name+" owner: reason is required before saving", 'is needed' in await ev("(document.querySelector('.lz-dlg')||{}).innerText||''") and not await ev("__RPC.some(c=>c[0]==='gs_classify')"))
      await pg.select_option(".lz-dlg select[name=section]","workforce"); await pg.fill(".lz-dlg textarea[name=why]","CRM Officer is front-line staff"); await pg.click(".lz-dlg [data-lz-ok]"); await pg.wait_for_timeout(1200)
      c=await ev("__RPC.filter(c=>c[0]==='gs_classify').map(c=>c[1])")
      ok(name+" owner: Save sends gs_classify with kind, id, section and reason", c and c[-1]=={'kind_':'position','id_':6,'section_':'workforce','reason_':'CRM Officer is front-line staff'}, json.dumps(c[-1:]))
      t=await ev(TXT)
      ok(name+" owner: list and log refresh after saving", '1 position and 2 departments' in t and 'CRM Officer is front-line staff' in t, t[t.find('Not yet'):t.find('Not yet')+80].replace('\n',' | '))
      # refusal stays in dialog
      await ev("window.__GSERR=true"); await pg.click("[data-gs-classify='position:3']"); await pg.wait_for_timeout(400)
      await pg.select_option(".lz-dlg select[name=section]","board"); await pg.fill(".lz-dlg textarea[name=why]","seat"); await pg.click(".lz-dlg [data-lz-ok]"); await pg.wait_for_timeout(700)
      ok(name+" owner: a database refusal shows in the dialog, which stays open", 'does not fit' in await ev("(document.querySelector('.lz-dlg-err')||{}).innerText||''"))
      await pg.click("[data-lz-cancel]"); await ev("window.__GSERR=false")
      ok(name+" owner: Governance sections in the Organization menu", await ev("!!document.querySelector('#side-nav .dm-s[data-go=\"co:gov\"]')"))
      ok(name+" owner: page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(name+" owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # staff
      ctx,pg,errs=await page(b,vp,dsf,'staff'); ev=pg.evaluate
      ok(name+" staff: staff mode", await ev("document.body.classList.contains('staff-mode')")); await ev("document.querySelector(\".hq-nav .nav-i[data-tab='company'][data-co-tab='overview']\").click()"); await pg.wait_for_timeout(1200)
      ok(name+" staff: Organization shows the Governance sections entry", await ev("!!document.querySelector('#co-view [data-co-go=\"gov\"]')"))
      await pg.click("#co-view [data-co-go='gov']"); await pg.wait_for_timeout(1000); t=await ev(TXT)
      ok(name+" staff: sees the nine sections", await ev("document.querySelectorAll('#co-view .gs-grid .gs-card').length")==9)
      ok(name+" staff: no classify buttons, no unclassified list, no structure log", await ev("document.querySelectorAll('[data-gs-classify]').length")==0 and 'Not yet in a section' not in t and 'Structure changes' not in t)
      ok(name+" staff: never queries the governance log", 'gov_security_events' not in (await ev("window.__FROM||[]")))
      await ev(COGO,"gs-executives"); await pg.wait_for_timeout(900); t=await ev(TXT)
      await pg.click("#co-view details summary"); await pg.wait_for_timeout(200); t=await ev(TXT)
      ok(name+" staff: sees offices and duties but not permissions", 'Chief Executive Officer' in t and 'Run daily operations' in t and 'Permissions' not in t and 'See finance figures' not in t)
      await pg.screenshot(path=f"{SHOT}/gs-{name}-staff-executives.png", full_page=True)
      ok(name+" staff: no page errors", not errs, errs[:2]); await ctx.close()
    # before the database release: friendly message
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,None,"window.__GSOFF=true;"); ev=pg.evaluate
    await ev(GO,"co:gov"); await pg.wait_for_timeout(1200); t=await ev(TXT)
    ok("phone owner: before the database release the screen says so plainly", 'not switched on yet' in t, t[:80])
    ok("phone owner: no page errors when switched off", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
