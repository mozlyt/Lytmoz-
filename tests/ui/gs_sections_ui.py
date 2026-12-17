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
      # open a section: its own page with header, sideways tabs and dashboard cards
      TAB="(k)=>document.querySelector('#co-view .gs-tabs [data-gs-tab=\"'+k+'\"]').click()"
      CARD="(t)=>{var c=[...document.querySelectorAll('#co-view .own-card')].find(e=>e.querySelector('strong').textContent===t);return c?[...c.querySelectorAll('.own-row')].map(r=>r.querySelector('small').textContent+'='+r.querySelector('b').textContent).join(';'):null}"
      await pg.click("[data-co-go='gs-executives']"); await pg.wait_for_timeout(900); t=await ev(TXT)
      c=await ev("__RPC.filter(c=>c[0]==='gs_section').map(c=>c[1])")
      ok(name+" owner: Executives opens through gs_section(key_)", c and c[-1]=={'key_':'executives'}, json.dumps(c[-1:]))
      ok(name+" owner: page heading is the section's own name, purpose and icon", await ev("document.getElementById('co-title').textContent")=='Executives' and await ev("document.getElementById('co-sub').textContent")=='Executives section.' and await ev("document.querySelector('[data-panel=\"company\"] > .head use').getAttribute('href')")=='#i-case')
      tabs=await ev("[...document.querySelectorAll('#co-view .gs-tabs .own-tab')].map(b=>b.innerText.trim())")
      ok(name+" owner: tab row is Dashboard, Offices, Duties & authority, Departments & teams, Changes, CEO, Executive team", tabs==['Dashboard','Offices','Duties & authority','Departments & teams','Changes','CEO','Executive team'], json.dumps(tabs))
      ok(name+" owner: Dashboard tab is selected first", await ev("document.querySelector('#co-view .gs-tabs [aria-current=\"page\"]').dataset.gsTab")=='dash')
      if name=='phone': ok(name+" owner: the tab row slides sideways (wider than the screen, scrolls)", await ev("(function(n){return n.scrollWidth>n.clientWidth && getComputedStyle(n).overflowX==='auto'})(document.querySelector('#co-view .gs-tabs'))"))
      ok(name+" owner: Offices card counts total, filled, vacant, acting", await ev(CARD,'Offices')=='Total=1;Filled=1;Vacant=0;Acting=0', await ev(CARD,'Offices'))
      ok(name+" owner: Duties card counts duties, authority and permissions", await ev(CARD,'Duties & authority')=='Duties written=1 of 1;Authority set=1 of 1;Offices with permissions=1', await ev(CARD,'Duties & authority'))
      ok(name+" owner: Changes card counts this section's recorded changes", (await ev(CARD,'Changes') or '').startswith('Recorded changes=1;'), await ev(CARD,'Changes'))
      ok(name+" owner: nothing to settle shows the calm card", 'Nothing is waiting for you' in t)
      await pg.screenshot(path=f"{SHOT}/gs-{name}-executives.png", full_page=False)
      await ev(TAB,'offices'); await pg.wait_for_timeout(300); t=await ev(TXT)
      ok(name+" owner: Offices tab shows the CEO and who holds it", 'Chief Executive Officer' in t and 'Kofi Boateng' in t and 'Leads daily operations.' in t)
      ok(name+" owner: chosen tab is marked", await ev("document.querySelector('#co-view .gs-tabs [aria-current=\"page\"]').dataset.gsTab")=='offices')
      await ev(TAB,'duties'); await pg.wait_for_timeout(300); t=await ev(TXT)
      ok(name+" owner: Duties tab shows duties, authority and permissions", 'Run daily operations' in t and 'Approves spending' in t and 'See finance figures' in t)
      await pg.screenshot(path=f"{SHOT}/gs-{name}-executives-duties.png", full_page=False)
      ok(name+" owner: a section opens as its own app (no 'All sections' back link)", 'All sections' not in t)
      # inner screens: CEO and Executive team are tabs inside the Executives app
      await pg.click("#co-view .gs-tabs [data-co-go='ceo']"); await pg.wait_for_timeout(1200)
      ok(name+" owner: CEO opens inside the Executives app, tab row kept, CEO tab marked", await ev("document.getElementById('co-title').textContent")=='Executives' and await ev("(document.querySelector('#co-view .gs-tabs [aria-current=\"page\"]')||{}).innerText")=='CEO', await ev("document.getElementById('co-title').textContent"))
      await pg.screenshot(path=f"{SHOT}/gs-{name}-executives-ceo.png", full_page=False)
      await ev(TAB,'duties'); await pg.wait_for_timeout(900)
      ok(name+" owner: from the CEO tab, Duties & authority goes back into the section app", await ev("document.querySelector('#co-view .gs-tabs [aria-current=\"page\"]').dataset.gsTab")=='duties' and 'Run daily operations' in await ev(TXT))
      await ev(TAB,'changes'); await pg.wait_for_timeout(300); t=await ev(TXT)
      ok(name+" owner: Changes tab shows the change and its reason", 'CEO is the executive office' in t)
      ok(name+" owner: CEO tab opens the existing CEO screen", await ev("!!document.querySelector('#co-view .gs-tabs [data-co-go=\"ceo\"]')"))
      # management: department + team + acting, something to settle
      await ev(COGO,"gs-management"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" owner: each section remembers its own tab (Management opens on Dashboard)", await ev("document.querySelector('#co-view .gs-tabs [aria-current=\"page\"]').dataset.gsTab")=='dash')
      ok(name+" owner: Management cards count the acting holder, department and team", await ev(CARD,'Offices')=='Total=1;Filled=1;Vacant=0;Acting=1' and await ev(CARD,'Departments & teams')=='Departments=1;Teams=1;Without a head=0', str(await ev(CARD,'Offices'))+' / '+str(await ev(CARD,'Departments & teams')))
      await ev(TAB,'units'); await pg.wait_for_timeout(300); t=await ev(TXT)
      ok(name+" owner: Departments tab shows Tech with its head and team", 'Tech' in t and 'Head: Kofi Boateng' in t and 'Web' in t)
      await ev(TAB,'offices'); await pg.wait_for_timeout(300); t=await ev(TXT)
      ok(name+" owner: acting holder is marked on the Offices tab", 'Acting' in t and '(acting)' in t)
      # board: a vacancy to settle
      await ev(COGO,"gs-board"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+" owner: a vacant office shows as something to settle and highlights the card", '1 to settle in Board' in t and '1 vacant office' in t and await ev("!!document.querySelector('#co-view .own-card.hot')"), t[:200].replace('\n',' | '))
      await pg.screenshot(path=f"{SHOT}/gs-{name}-board.png", full_page=False)
      # founder and ownership live in the existing Owner / Founder app (no second page)
      await ev(COGO,"gov"); await pg.wait_for_timeout(900)
      ok(name+" owner: Founder and Ownership cards say they are managed in the Owner / Founder app", (await ev("document.querySelector('#co-view [data-go=\"owner:dash\"]').innerText")).count('Owner / Founder app')==1 and await ev("document.querySelectorAll('#co-view .gs-grid [data-go=\"owner:dash\"]').length")==2)
      await pg.screenshot(path=f"{SHOT}/gs-{name}-overview.png", full_page=False)
      await pg.click("#co-view .gs-grid [data-go='owner:dash']"); await pg.wait_for_timeout(900)
      ok(name+" owner: the Founder card opens the existing Owner / Founder app", await ev("!document.querySelector('[data-panel=\"owner\"]').hidden"))
      await ev(GO,"co:gs-founder"); await pg.wait_for_timeout(900)
      ok(name+" owner: an old link to a Founder section page also lands in the Owner / Founder app", await ev("!document.querySelector('[data-panel=\"owner\"]').hidden"))
      await ev(GO,"co:departments"); await pg.wait_for_timeout(900)
      ok(name+" owner: leaving the sections puts the Organization heading and icon back", await ev("document.querySelector('[data-panel=\"company\"] > .head use').getAttribute('href')")=='#i-org' and await ev("document.getElementById('co-title').textContent")!='Founder')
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
      apps=await ev("[...document.querySelectorAll('#dm-ghr > .dm-a, #dm-ghr > .dm-sec')].map(b=>b.dataset.go+'|'+b.querySelector('span').innerText.trim())")
      ok(name+" owner: Governance & HR lists Owner, Board, CEO & Executive, then Directors, Management, Administration, Supervision, Workforce as apps", apps[:8]==['owner|Owner / Founder','co:gs-board|Board of Directors','co:gs-executives|CEO & Executive Management','co:gs-directors|Directors','co:gs-management|Management','co:gs-administration|Administration','co:gs-supervision|Supervision','co:gs-workforce|Workforce / Labor'], json.dumps(apps[:9]))
      ok(name+" owner: Board seats listed under App 02", await ev("[...document.querySelectorAll('#dm-ghr .dm-s')].some(b=>b.dataset.go==='co:board'&&b.innerText.trim()==='Board seats')"))
      await ev(GO,"co:gs-board"); await pg.wait_for_timeout(1200)
      ok(name+" owner: App 02 opens the Board app with its own heading and icon", await ev("document.getElementById('co-title').textContent")=='Board' and await ev("document.querySelector('[data-panel=\"company\"] > .head use').getAttribute('href')")=='#i-gavel')
      await pg.click("#co-view .gs-tabs [data-co-go='board']"); await pg.wait_for_timeout(1200)
      ok(name+" owner: Board seats is a tab inside the Board app", await ev("document.getElementById('co-title').textContent")=='Board' and await ev("(document.querySelector('#co-view .gs-tabs [aria-current=\"page\"]')||{}).innerText")=='Board seats' and len(await ev(TXT))>60)
      await pg.screenshot(path=f"{SHOT}/gs-{name}-board-seats.png", full_page=False)
      await ev(GO,"co:gs-workforce"); await pg.wait_for_timeout(1200)
      ok(name+" owner: Workforce app opens from the menu with Members & staff and Time off tabs", await ev("document.getElementById('co-title').textContent")=='Workforce / Labor' and await ev("[...document.querySelectorAll('#co-view .gs-tabs .own-tab')].map(b=>b.innerText.trim()).slice(-2).join(',')")=='Members & staff,Time off')
      ok(name+" owner: page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(name+" owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # staff
      ctx,pg,errs=await page(b,vp,dsf,'staff'); ev=pg.evaluate
      ok(name+" staff: staff mode", await ev("document.body.classList.contains('staff-mode')")); await ev("document.querySelector(\".hq-nav .nav-i[data-tab='company'][data-co-tab='overview']\").click()"); await pg.wait_for_timeout(1200)
      ok(name+" staff: the staff menu has a Governance entry", await ev("!!document.querySelector('.hq-nav .nav-i[data-co-tab=\"gov\"]')"))
      ok(name+" staff: Organization shows the Governance sections entry", await ev("!!document.querySelector('#co-view [data-co-go=\"gov\"]')"))
      await pg.click("#co-view [data-co-go='gov']"); await pg.wait_for_timeout(1000); t=await ev(TXT)
      ok(name+" staff: sees the nine sections", await ev("document.querySelectorAll('#co-view .gs-grid .gs-card').length")==9)
      ok(name+" staff: Founder and Ownership are shown but not clickable", await ev("document.querySelectorAll('#co-view .gs-grid .gs-static').length")==2 and await ev("document.querySelectorAll('#co-view [data-go^=\"owner\"]').length")==0)
      ok(name+" staff: no classify buttons, no unclassified list, no structure log", await ev("document.querySelectorAll('[data-gs-classify]').length")==0 and 'Not yet in a section' not in t and 'Structure changes' not in t)
      ok(name+" staff: never queries the governance log", 'gov_security_events' not in (await ev("window.__FROM||[]")))
      await ev(COGO,"gs-executives"); await pg.wait_for_timeout(900); t=await ev(TXT)
      tabs=await ev("[...document.querySelectorAll('#co-view .gs-tabs .own-tab')].map(b=>b.innerText.trim())")
      ok(name+" staff: tabs without Changes; CEO and Executive team still there", tabs==['Dashboard','Offices','Duties & authority','Departments & teams','CEO','Executive team'], json.dumps(tabs))
      ok(name+" staff: dashboard has no owner to-do card and no permission figures", 'Nothing is waiting' not in t and 'to settle' not in t and 'Offices with permissions' not in t)
      await ev("document.querySelector('#co-view .gs-tabs [data-gs-tab=\"duties\"]').click()"); await pg.wait_for_timeout(300); t=await ev(TXT)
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
