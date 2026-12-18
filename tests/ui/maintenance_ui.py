# Browser checks: App 31 Maintenance. Owner on phone and desktop; a maintenance manager (maintenance.manage);
# a technician with no grant who was given a job; a staff member who reports faults.
# Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/maintenance-stub.js').read()
SHOT='docs/evidence/maintenance'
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
  if mtrole: await pg.add_init_script("window.__MTROLE='"+mtrole+"';")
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
      ok(f"{name} owner: App 31 is a working tile on Home", await ev("!!document.querySelector('.hl-app[data-go=\"maintenance\"]:not(.planned)')"))
      await ev(GO,"maintenance"); await pg.wait_for_timeout(1200); t=await ev(TXT,'maintenance')
      ok(f"{name} owner: Maintenance opens on Overview with the urgent fault first", 'Not assigned' in t and 'Servicing due' in t and 'Urgent · Treatment bed, room 1' in t and 'GH₵390.00' in t, t[:300])
      ok(f"{name} owner: tabs and buttons share one sideways line", await ev(ONEROW,'maintenance')=='ok', await ev(ONEROW,'maintenance'))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-maintenance.png", full_page=True)
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"maintenance\"] [data-mn-act=\"assign\"]')].find(x=>x.closest('.lzf-row,tr')&&x.closest('.lzf-row,tr').textContent.includes('Treatment bed'));b&&b.click()}")
      await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      kw=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.to.options].find(x=>/Kwesi/.test(x.textContent));return o&&o.value}")
      await dialog_submit(pg,{'to':kw})
      call=await ev(LAST,'mn_assign'); ok(f"{name} owner: Assign gives the bed to Kwesi", call and call[1].get('to_')==kw and kw, call)
      await ev(CLICK,'[data-panel="maintenance"] [data-mn-tab="jobs"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'maintenance')
      ok(f"{name} owner: Jobs lists every job with status and cost", all(x in t for x in ('MT-0001','MT-0002','MT-0003','Water heater','fixed','closed','GH₵350.00')), t[:300])
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"maintenance\"] [data-mn-act=\"view\"]')].find(x=>x.closest('tr,.lzf-row')&&x.closest('tr,.lzf-row').textContent.includes('MT-0001'));b&&b.click()}"); await pg.wait_for_selector('.lz-dlg', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: Details shows the fix and its cost", 'Replaced heating element' in d and 'GH₵350.00' in d and 'Kwesi' in d, d[:300])
      await close_dialog(pg)
      await ev(CLICK,'[data-panel="maintenance"] [data-mn-tab="servicing"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'maintenance')
      ok(f"{name} owner: Servicing shows the plans, the overdue one and the switched-off one", 'Descale and check the seals' in t and 'Generator, back yard' in t and 'switched off' in t, t[:300])
      await ev(CLICK,'[data-panel="maintenance"] [data-mn-act="plan"]'); await dialog_submit(pg,{'what':'Fans, reception','task':'Clean the blades','every':'14'})
      call=await ev(LAST,'mn_plan_save'); ok(f"{name} owner: + Servicing plan saves a described item every 14 days", call and call[1].get('what_')=='Fans, reception' and call[1].get('every_days_')==14 and call[1].get('asset_id_') is None, call)
      ok(f"{name} owner: no page errors", not errs, errs[:2]); await ctx.close()
      # Manager Mana: closes a report
      ctx,pg,errs=await page(b,vp,dsf,'staff',['maintenance.manage'],'manager'); ev=pg.evaluate
      await pg.wait_for_timeout(600); await ev(CLICK,'.ws-b[data-go="maintenance"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'maintenance')
      ok(f"{name} manager: she sees the overview with the urgent fault", 'Urgent · Treatment bed, room 1' in t, t[:300])
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"maintenance\"] [data-mn-act=\"cancel\"]')].find(x=>x.closest('.lzf-row,tr')&&x.closest('.lzf-row,tr').textContent.includes('Treatment bed'));b&&b.click()}")
      await dialog_submit(pg,{'n':'Bed replaced instead'})
      call=await ev(LAST,'mn_set'); ok(f"{name} manager: Close sends the reason", call and call[1].get('status_')=='cancelled' and 'replaced' in call[1].get('note_',''), call)
      ok(f"{name} manager: no page errors", not errs, errs[:2]); await ctx.close()
      # Technician Kwesi: no grant; his job and his servicing
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'tech'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      ok(f"{name} tech: every staff member has a Maintenance button", await ev("!!document.querySelector('.ws-b[data-go=\"maintenance\"]')"))
      await ev(CLICK,'.ws-b[data-go="maintenance"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'maintenance')
      ok(f"{name} tech: My jobs shows his water-heater job and overdue servicing, no overview", 'My jobs' in t and 'Water heater, shower' in t and 'Descale and check the seals' in t and 'Not assigned' not in t, t[:300])
      ok(f"{name} tech: he cannot assign or plan", not await ev("!!document.querySelector('[data-panel=\"maintenance\"] [data-mn-act=\"assign\"],[data-panel=\"maintenance\"] [data-mn-act=\"plan\"],[data-panel=\"maintenance\"] [data-mn-act=\"cancel\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-tech-maintenance.png", full_page=True)
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"maintenance\"] [data-mn-act=\"done\"]')][0];b&&b.click()}"); await dialog_submit(pg,{'n':'Reset the thermostat and replaced the fuse','c':'25'})
      call=await ev(LAST,'mn_set'); ok(f"{name} tech: Mark fixed sends what he did and the GH₵25 cost", call and call[1].get('status_')=='done' and call[1].get('cost_')==25 and 'thermostat' in call[1].get('note_',''), call)
      await ev(CLICK,'[data-panel="maintenance"] [data-mn-act="serviced"]'); await dialog_submit(pg,{'n':'Descaled'})
      call=await ev(LAST,'mn_plan_done'); ok(f"{name} tech: Record service sends the note with no cost", call and call[1].get('note_')=='Descaled' and call[1].get('cost_') is None, call)
      ok(f"{name} tech: no page errors", not errs, errs[:2]); await ctx.close()
      # Staff Sena: reports faults and follows her reports
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'staff'); ev=pg.evaluate
      await pg.wait_for_timeout(600); await ev(CLICK,'.ws-b[data-go="maintenance"]'); await pg.wait_for_timeout(1200)
      await ev(CLICK,'[data-panel="maintenance"] [data-mn-tab="reported"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'maintenance')
      ok(f"{name} staff: My reports shows her reports and their status", 'Treatment bed, room 1' in t and 'Steam cabinet' in t and 'fixed' in t, t[:300])
      await ev(CLICK,'[data-panel="maintenance"] [data-mn-act="report"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      st=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.asset.options].find(x=>/Steam cabinet/.test(x.textContent));return o&&o.value}")
      await dialog_submit(pg,{'asset':st,'problem':'Door seal torn','pr':'urgent'})
      call=await ev(LAST,'mn_report'); ok(f"{name} staff: + Report a fault sends the item, problem and urgency", call and str(call[1].get('asset_id_'))==st and call[1].get('priority_')=='urgent' and call[1].get('problem_')=='Door seal torn', call)
      await pg.screenshot(path=f"{SHOT}/{name}-staff-maintenance.png", full_page=True)
      ok(f"{name} staff: no Fleet button for staff without Maintenance access", not await ev("!!document.querySelector('[data-panel=\"maintenance\"] [data-go=\"fleet\"]')"))
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
