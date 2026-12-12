# Browser checks: Payments shows the separation-of-duties rule (Governance Code G2.1) and who confirmed each payment.
# Stubbed data (owner-stub.js). Serve the repo on :8765 first. The database enforces the rule (tests/db/payment_separation_test.sql);
# this checks the screen explains it instead of showing an error.
import asyncio, os
from playwright.async_api import async_playwright
ROOT=os.path.dirname(os.path.abspath(__file__))
OWNER=open(ROOT+'/owner-stub.js').read()
PAYS="payments:[{id:1,status:'pending',client_id:'u1',amount_cents:40000,currency:'GHS',method:'momo',reference:'K1',created_at:new Date().toISOString(),invoices:{id:7,description:'Build',amount_cents:100000,paid_cents:0,currency:'GHS'}},{id:2,status:'pending',client_id:'c9',amount_cents:10000,currency:'GHS',method:'momo',reference:'K2',created_at:new Date().toISOString(),invoices:{id:7,description:'Build',amount_cents:100000,paid_cents:0,currency:'GHS'}},{id:3,status:'confirmed',client_id:'c9',reviewed_by:'s1',amount_cents:5000,currency:'GHS',method:'cash',created_at:new Date().toISOString(),invoices:{id:7,description:'Build',amount_cents:100000,paid_cents:5000,currency:'GHS'}}]"
STAFF_PROFILES="profiles:[{id:'u1',name:'Mensah Augustus',role:'staff',email:'x@lytmoz.com'},{id:'s1',name:'Ama Mensah',role:'staff'},{id:'c9',name:'Kofi Client',role:'client'}]"
OWNER_PROFILES="profiles:[{id:'u1',name:'Mensah Augustus',role:'admin',email:'x@lytmoz.com'},{id:'s1',name:'Ama Mensah',role:'staff'},{id:'c9',name:'Kofi Client',role:'client'}]"
R=[]
def ok(n,c,i=""):
  R.append((n,bool(c),i)); print(("PASS " if c else "FAIL ")+n+(" — "+str(i) if i and not c else ""), flush=True)
async def run(b, who, profiles, role):
  stub=OWNER.replace("payments:[{id:1,status:'pending'}]",PAYS).replace("profiles:[{id:'u1',name:'Mensah Augustus',role:'admin',email:'x@lytmoz.com'}]",profiles)
  if role!='owner': stub=stub.replace("my_org_role:'owner'","my_org_role:'"+role+"',my_workspace:{positions:[{title:'Accountant'}],permissions:['finance.view','finance.approve'],blocks:['duties','finance']}")
  ctx=await b.new_context(viewport={"width":412,"height":915},device_scale_factor=2); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e)))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=stub, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  box='ws-view' if role!='owner' else 'payments'
  if role!='owner': await pg.evaluate("(()=>{var b=document.createElement('button');b.dataset.wsGo='b:finance';document.body.appendChild(b);b.click()})()")
  else: await pg.evaluate("(()=>{var b=document.querySelector('.hq-nav .nav-i[data-tab=\"payments\"]');b.hidden=false;b.click()})()")
  await pg.wait_for_timeout(1500)
  html=await pg.evaluate(f"(document.getElementById('{box}')||{{}}).innerHTML||''"); txt=await pg.evaluate(f"(document.getElementById('{box}')||{{}}).innerText||''")
  return pg, ctx, html, txt, errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    pg,ctx,html,txt,errs=await run(b,"staff",STAFF_PROFILES,"head")
    ok("staff: no Confirm button on a payment they reported", 'You reported this' in txt and 'data-wsp-ok="1"' not in html and 'data-wsp-no="1"' not in html, html[:400])
    ok("staff: told why, in plain words", 'You reported this · someone else confirms it' in txt, txt)
    ok("staff: other people's payments can still be confirmed", 'data-wsp-ok="2"' in html and 'data-wsp-no="2"' in html, html[:600])
    await pg.locator("#ws-view").screenshot(path=os.path.join(ROOT,'..','..','docs','evidence','governance','payments-sod-staff-phone.png'))
    ok("staff: no page errors", not errs, errs); await ctx.close()
    pg,ctx,html,txt,errs=await run(b,"owner",OWNER_PROFILES,"owner")
    ok("owner: keeps full authority, buttons on every waiting payment", 'data-pay-ok="1"' in html and 'data-pay-ok="2"' in html and 'You reported this' not in txt)
    ok("owner: sees who confirmed", 'Confirmed by Ama Mensah' in txt, txt)
    ok("owner: no page errors", not errs, errs); await ctx.close(); await b.close()
  f=[r for r in R if not r[1]]; print(f"\n{len(R)-len(f)} of {len(R)} passed"); raise SystemExit(1 if f else 0)
asyncio.run(main())
