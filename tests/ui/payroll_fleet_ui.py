# Browser checks: App 8 Payroll and App 9 Fleet Management. Owner on phone and desktop; the preparer (who also
# manages the fleet); an ordinary staff member (own payslips only); a driver with no grants. Serve the repo on :8765.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/payroll-fleet-stub.js').read()
SHOT='docs/evidence/payroll-fleet'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
DLG="()=>{var d=document.querySelector('.lz-dlg');return d?d.innerText:''}"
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
async def close_dialog(pg):
  await pg.evaluate("()=>{var f=document.querySelector('.lz-dlg form');if(f)f.requestSubmit()}"); await pg.wait_for_timeout(400)
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      for k,no in (('payroll',8),('fleet',9)):
        ok(f"{name} owner: App {no} is a working tile on Home", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      # 8 Payroll
      await ev(GO,"payroll"); await pg.wait_for_timeout(1200); t=await ev(TXT,'payroll')
      ok(f"{name} owner: Payroll opens on Overview; the waiting run asks for approval", 'Approve pay run: GHS' in t and 'Take-home pay' in t, t[:250])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-payroll.png", full_page=True)
      await ev(CLICK,'[data-panel="payroll"] [data-pr-act="approve"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      await ev("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(700)
      call=await ev(LAST,'pr_set'); ok(f"{name} owner: Approve sends the run as approved", call and call[1].get('status_')=='approved', call)
      await ev(CLICK,'[data-panel="payroll"] [data-pr-tab="runs"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'payroll')
      ok(f"{name} owner: Pay runs lists the paid, cancelled and waiting runs", 'paid' in t and 'cancelled' in t and 'waiting for approval' in t, t[:300])
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"payroll\"] [data-pr-act=\"open\"]')].pop();b&&b.click()}"); await pg.wait_for_timeout(400); t=await ev(TXT,'payroll')
      ok(f"{name} owner: a paid run shows each payslip with its lines and reference", 'Senior massage therapist' in t and 'SSNIT (employee)' in t and 'MoMo 1234567' in t, t[:400])
      await ev(CLICK,'[data-panel="payroll"] [data-pr-act="slip"]'); await pg.wait_for_selector('.lz-dlg', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: the payslip shows basic, lines and take-home", 'Basic' in d and 'Take-home' in d and 'SSNIT (employee)' in d and 'Employer pays' in d, d[:300])
      await close_dialog(pg)
      await ev(CLICK,'[data-panel="payroll"] [data-pr-tab="rules"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'payroll')
      ok(f"{name} owner: Deductions shows the rules (one off) and the approval limit", 'SSNIT (employer)' in t and 'off' in t and 'Approval limit' in t, t[:300])
      await ev(CLICK,'[data-panel="payroll"] [data-pr-act="rule"]'); await dialog_submit(pg,{'name':'Welfare','side':'employee','rate':'1','on':'yes'})
      call=await ev(LAST,'pr_rules_save'); ok(f"{name} owner: a new rule is saved with its rate and switched on", call and call[1].get('rate_')==1 and call[1].get('active_') is True, call)
      await ev(CLICK,'[data-panel="payroll"] [data-pr-act="new"]'); await dialog_submit(pg,{'month':'2027-02','cur':'GHS'})
      call=await ev(LAST,'pr_create'); ok(f"{name} owner: New pay run sends the first day of the month", call and call[1].get('period_')=='2027-02-01' and call[1].get('currency_')=='GHS', call)
      # 9 Fleet
      await ev(GO,"fleet"); await pg.wait_for_timeout(1200); t=await ev(TXT,'fleet')
      ok(f"{name} owner: Fleet opens on Overview with the insurance and licence reminders", 'insurance ends' in t and 'Driving licence ends' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-fleet.png", full_page=True)
      await ev(CLICK,'[data-panel="fleet"] [data-fl-tab="vehicles"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'fleet')
      ok(f"{name} owner: Vehicles shows the bike, its driver and odometer", 'GR 1234-26' in t and 'Other Staff' in t and '1,100 km' in t, t[:300])
      await ev(CLICK,'[data-panel="fleet"] [data-fl-act="edit"]'); await dialog_submit(pg,{'plate':'GE 555-27','kind':'car','model':'Toyota Vitz','ins':'2027-06-30'})
      call=await ev(LAST,'fl_vehicle_save'); ok(f"{name} owner: + Vehicle saves plate, kind and insurance date", call and call[1].get('plate_')=='GE 555-27' and call[1].get('kind_')=='car' and call[1].get('insurance_until_')=='2027-06-30' and call[1].get('vehicle_id_') is None, call)
      await ev(CLICK,'[data-panel="fleet"] [data-fl-tab="logs"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'fleet')
      ok(f"{name} owner: Logs shows fuel with its pending expense and the incident", 'expense pending' in t and 'Achimota junction' in t, t[:300])
      ok(f"{name} owner: every screen fits the width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # Preparer (pay_manage + payroll.approve + fleet.manage) — cannot approve their own run
      ctx,pg,errs=await page(b,vp,dsf,'staff',['employees.pay_manage','payroll.approve','fleet.manage'],'preparer'); ev=pg.evaluate
      ok(f"{name} preparer: Payroll and Fleet are in the workspace", await ev("!!document.querySelector('.ws-b[data-go=\"payroll\"]')&&!!document.querySelector('.ws-b[data-go=\"fleet\"]')"))
      await ev(CLICK,'.ws-b[data-go="payroll"]'); await pg.wait_for_timeout(1200)
      await ev(CLICK,'[data-panel="payroll"] [data-pr-tab="runs"]'); await pg.wait_for_timeout(300)
      ok(f"{name} preparer: no Approve button on the run they prepared", await ev("!document.querySelector('[data-panel=\"payroll\"] [data-pr-act=\"approve\"]')"))
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"payroll\"] [data-pr-act=\"open\"]')][0];b&&b.click()}"); await pg.wait_for_timeout(400)
      ok(f"{name} preparer: the waiting run cannot be edited (no + Line)", await ev("!document.querySelector('[data-panel=\"payroll\"] [data-pr-act=\"line\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-preparer-run.png", full_page=True)
      ok(f"{name} preparer: no page errors", not errs, errs[:2]); await ctx.close()
      # Ordinary staff member: own payslips only
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'staff'); ev=pg.evaluate
      ok(f"{name} staff: My payslips is in every workspace; Fleet is not", await ev("!!document.querySelector('.ws-b[data-go=\"payroll\"]')&&!document.querySelector('.ws-b[data-go=\"fleet\"]')"))
      await ev(CLICK,'.ws-b[data-go="payroll"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'payroll')
      ok(f"{name} staff: she sees only My payslips with her take-home pay", 'My payslips' in t and 'GH₵3,107.50' in t and 'Pay runs' not in t and 'New pay run' not in t, t[:300])
      await ev(CLICK,'[data-panel="payroll"] [data-pr-act="slip"]'); await pg.wait_for_selector('.lz-dlg', timeout=4000); d=await ev(DLG)
      ok(f"{name} staff: her payslip opens with every line", 'Advance repaid' in d and 'Paid' in d, d[:300])
      await close_dialog(pg); await pg.screenshot(path=f"{SHOT}/{name}-staff-payslips.png", full_page=True)
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
      # Driver with no grants
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'driver'); ev=pg.evaluate
      await pg.wait_for_timeout(500)
      ok(f"{name} driver: My vehicle appears in the workspace", await ev("!!document.querySelector('.ws-b[data-go=\"fleet\"]')"))
      await ev(CLICK,'.ws-b[data-go="fleet"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'fleet')
      ok(f"{name} driver: he sees his bike, with no + Vehicle and no Edit", 'GR 1234-26' in t and await ev("!document.querySelector('[data-panel=\"fleet\"] [data-fl-act=\"edit\"]')"), t[:200])
      await ev(CLICK,'[data-panel="fleet"] [data-fl-act="log"]'); await dialog_submit(pg,{'kind':'mileage','odo':'1250'})
      call=await ev(LAST,'fl_log_add'); ok(f"{name} driver: he logs mileage for his bike", call and call[1].get('kind_')=='mileage' and call[1].get('odometer_')==1250, call)
      await pg.screenshot(path=f"{SHOT}/{name}-driver-fleet.png", full_page=True)
      ok(f"{name} driver: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
