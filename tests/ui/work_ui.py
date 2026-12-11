# Browser checks for connected work (Sales, Helpdesk) and App 73 Connected businesses (stubbed data, no network).
# Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
ROOT=os.path.dirname(os.path.abspath(__file__))
OWNER=open(ROOT+'/owner-stub.js').read(); WORK=open(ROOT+'/work-stub.js').read(); HD=open(ROOT+'/helpdesk-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','connections'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(id)=>(document.getElementById(id)||{}).innerText||''"
BR="(a)=>__BRIDGE.filter(b=>b.action===a)"
CALLED="(n)=>__RPC.filter(c=>c[0]===n).map(c=>c[1])"
async def page(b,vp,dsf,pre="",body=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e)))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+body, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def wait(pg,ms=700): await pg.wait_for_timeout(ms)
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      # ---------- owner: App 73 ----------
      ctx,pg,errs=await page(b,vp,dsf,body=OWNER+"\n"+WORK); ev=pg.evaluate; who=name+" owner: "
      ok(who+"App 73 opens Connected businesses from the menu", await ev("!!document.querySelector('#dm-isc .dm-a[data-go=\"cx\"]')") and await ev("!document.querySelector('[data-dm-planned=\"73\"]')"))
      ok(who+"App 19 opens Sales from the menu", await ev("!!document.querySelector('#dm-smw .dm-a[data-go=\"sl\"]')"))
      await ev(GO,"cx"); await wait(pg); t=await ev(TXT,"cx-root")
      ok(who+"MOZLYT is listed, switched off, with Studio's description waiting", 'MOZLYT' in t and 'Off' in t and 'drafted by Studio' in t and 'Customer chats' in t and 'Helpdesk' in t)
      await pg.screenshot(path=f"{SHOTS}/cx-owner-{name}-waiting.png")
      await pg.click("[data-cx-accept='mozlyt']"); await wait(pg); t=await ev(TXT,"cx-root")
      ok(who+"accepting shows where each part's work goes", 'Description accepted' in t and 'Customer orders → 19 Sales' in t and 'Customer chats → 15 Helpdesk' in t)
      await pg.click("[data-cx-form='sw:mozlyt']"); await wait(pg,200); await pg.fill("[data-cx-sw='mozlyt'] [name=why]","Start the pilot"); await pg.click("[data-cx-sw='mozlyt'] button[type=submit]"); await wait(pg)
      ok(who+"switching on before the key is refused, with the reason", 'Set up the door key first' in await ev(TXT,"cx-root"))
      await pg.click("[data-cx-form='key:mozlyt']"); await wait(pg,200); await pg.click("[data-cx-key='mozlyt']"); await wait(pg); t=await ev(TXT,"cx-root")
      ok(who+"making the key shows only its fingerprint", 'Fingerprint for MOZLYT' in t and '9f2c' in t and 'This is not the key' in t)
      await pg.click("[data-cx-form='pub:mozlyt']"); await wait(pg,200); await pg.fill("[data-cx-pub='mozlyt'] [name=k]","sb_publishable_ABCDEFGHIJKLMNOP"); await pg.click("[data-cx-pub='mozlyt'] button[type=submit]"); await wait(pg)
      await pg.click("[data-cx-form='sw:mozlyt']"); await wait(pg,200); await pg.fill("[data-cx-sw='mozlyt'] [name=why]","Start the pilot"); await pg.click("[data-cx-sw='mozlyt'] button[type=submit]"); await wait(pg); t=await ev(TXT,"cx-root")
      ok(who+"switched on, every step ticked", 'Switched on. Staff with the jobs' in t and '✓ Switched on' in t and '✓ Door key made' in t)
      await pg.click("[data-cx-form='route:mozlyt.stock_orders']"); await wait(pg,200)
      await pg.select_option("[data-cx-route='mozlyt.stock_orders'] [name=kind]","deliveries"); await pg.click("[data-cx-route='mozlyt.stock_orders'] button[type=submit]"); await wait(pg,300)
      ok(who+"moving a part needs a reason", 'Give a reason' in await ev(TXT,"cx-root"))
      await pg.fill("[data-cx-route='mozlyt.stock_orders'] [name=why]","Dispatch team handles these"); await pg.click("[data-cx-route='mozlyt.stock_orders'] button[type=submit]"); await wait(pg); t=await ev(TXT,"cx-root")
      ok(who+"moved: stock orders now go to Shipping & Delivery", 'now goes to 66 Shipping & Delivery' in t and 'moved by you' in t)
      ok(who+"the record shows each step", 'Switched on' in t and 'Work moved' in t and 'Description accepted' in t)
      await pg.screenshot(path=f"{SHOTS}/cx-owner-{name}-on.png", full_page=False)
      # ---------- owner: Sales ----------
      await ev(GO,"sl"); await wait(pg,1200); t=await ev(TXT,"sl-root")
      ok(who+"Sales lists orders from both businesses, fetched fresh", 'Yaw Boateng' in t and 'Abena Ofori' in t and 'Adwoa Market Stall' in t and 'Green Valley Farm' in t and len(await ev(BR,'list'))>=3, t[:200])
      ok(who+"no chats in Sales", 'Kwame Buyer' not in t)
      ok(who+"opens on 'To take' when nothing is yours", await ev("document.querySelector('[data-cw-view=open]').getAttribute('aria-selected')")=='true')
      await pg.screenshot(path=f"{SHOTS}/sales-owner-{name}-queue.png")
      await pg.click("[data-cw-biz='farm']"); await wait(pg); t=await ev(TXT,"sl-root")
      ok(who+"filter by business", 'Adwoa Market Stall' in t and 'Yaw Boateng' not in t)
      await pg.click("[data-cw-biz='']"); await wait(pg)
      await pg.click("[data-cw-open] >> text=Yaw Boateng"); await wait(pg); t=await ev(TXT,"sl-root")
      ok(who+"an order shows MOZLYT's details from its description", 'Madina' in t and '2 × Massage mat' in t and 'Update the order' in t and '0240000002' in t, t[:300])
      await pg.click("[data-cw-take]"); await wait(pg); t=await ev(TXT,"sl-root")
      ok(who+"taking it", 'It is yours now' in t and 'With' in t and 'You' in t)
      await pg.select_option("[data-cw-action='0'] [name=p_status]","cancelled"); await pg.click("[data-cw-action='0'] button[type=submit]"); await wait(pg)
      ok(who+"MOZLYT's refusal shows on the form", 'Say why the order is cancelled' in await ev(TXT,"sl-root"))
      await pg.select_option("[data-cw-action='0'] [name=p_status]","confirmed"); await pg.click("[data-cw-action='0'] button[type=submit]"); await wait(pg,1000); t=await ev(TXT,"sl-root")
      c=(await ev(BR,'set'))[-1]
      ok(who+"confirming goes through the bridge with the item", c['business']=='mozlyt' and c['item']=='101' and c['args']['p_status']=='confirmed' and 'p_id' not in c['args'], str(c))
      ok(who+"the result and history show", 'Update the order: done in MOZLYT' in t and 'Taken' in t and 'Update the order' in t.split('History')[-1] and 'Confirmed' in t, t[-400:])
      await pg.click("[data-cw-form='note']"); await wait(pg,200); await pg.fill("#cw-note [name=t]","Customer will pay on delivery"); await pg.click("#cw-note button[type=submit]"); await wait(pg)
      ok(who+"a note lands in the history", 'Customer will pay on delivery' in await ev(TXT,"sl-root"))
      await pg.click("[data-cw-form='escalate']"); await wait(pg,200); await pg.fill("#cw-escalate [name=t]","Customer says he paid twice"); await pg.click("#cw-escalate button[type=submit]"); await wait(pg); t=await ev(TXT,"sl-root")
      ok(who+"escalating shows the reason", 'Escalated: Customer says he paid twice' in t and 'Escalated to managers' in t)
      await pg.click("[data-cw-form='assign']"); await wait(pg,500); await pg.select_option("#cw-assign [name=who]","s2"); await pg.click("#cw-assign button[type=submit]"); await wait(pg)
      ok(who+"moving it from someone needs a reason", 'Say why you are moving it' in await ev(TXT,"sl-root"))
      opts=await ev("[...document.querySelectorAll('#cw-assign [name=who] option')].map(o=>o.textContent).join('|')")
      ok(who+"the people list shows who is on leave", 'Efua Orders · 0 open · on leave' in opts, opts)
      await pg.fill("#cw-assign [name=why]","Ama is in a meeting"); await pg.click("#cw-assign button[type=submit]"); await wait(pg)
      ok(who+"assigned with a reason", 'Assigned.' in await ev(TXT,"sl-root"))
      await pg.screenshot(path=f"{SHOTS}/sales-owner-{name}-order.png", full_page=True)
      await pg.click("[data-cw-back]"); await wait(pg); await pg.click("[data-cw-view='cover']"); await wait(pg)
      ok(who+"Efua is on leave: the order shows under Needs cover", 'Yaw Boateng' in await ev(TXT,"sl-root"))
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
      # ---------- staff: order desk ----------
      ctx,pg,errs=await page(b,vp,dsf,pre="window.__ROLE='staff';window.__JOB='order';",body=OWNER+"\n"+WORK); ev=pg.evaluate; who=name+" order desk: "
      ok(who+"has a Sales entry, not Helpdesk", await ev("!document.querySelector('.nav-i.sl-staff').hidden && !!document.querySelector('.nav-i.sl-staff').offsetParent") and await ev("document.querySelector('.nav-i.hd-staff').hidden"))
      await pg.click(".nav-i.sl-staff"); await wait(pg,1200); t=await ev(TXT,"sl-root")
      ok(who+"sees both businesses' orders, no franchise stock orders", 'Yaw Boateng' in t and 'Adwoa Market Stall' in t and 'MOZLYT GH Madina' not in t)
      ok(who+"no manager views", await ev("!document.querySelector('[data-cw-view=cover]') && !document.querySelector('[data-cw-view=escalated]')"))
      await pg.click("[data-cw-open] >> text=Adwoa Market Stall"); await wait(pg); t=await ev(TXT,"sl-root")
      ok(who+"a farm order shows the farm's own fields and steps", 'Tomatoes' in t and 'Move the order' in t and 'Packed' in t)
      ok(who+"no Assign button for staff", await ev("!document.querySelector('[data-cw-form=assign]')"))
      await pg.select_option("[data-cw-action='0'] [name=p_step]","packed"); await pg.click("[data-cw-action='0'] button[type=submit]"); await wait(pg,1000)
      c=(await ev(BR,'step'))[-1]; t=await ev(TXT,"sl-root")
      ok(who+"moving a farm order goes to the farm, and acting takes it", c['business']=='farm' and c['item']=='1' and c['args']=={'p_step':'packed'} and 'You' in t, str(c))
      await pg.screenshot(path=f"{SHOTS}/sales-staff-{name}-farm-order.png", full_page=True)
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
      # ---------- staff: receptionist ----------
      ctx,pg,errs=await page(b,vp,dsf,pre="window.__ROLE='staff';window.__JOB='reception';",body=OWNER+"\n"+HD+"\n"+WORK); ev=pg.evaluate; who=name+" receptionist: "
      ok(who+"no Sales entry", await ev("document.querySelector('.nav-i.sl-staff').hidden"))
      await pg.click(".nav-i.hd-staff"); await wait(pg,1500); t=await ev(TXT,"hd-cw")
      ok(who+"Helpdesk shows MOZLYT chats above the tickets", 'From connected businesses' in t and 'Kwame Buyer' in t and 'MOZLYT' in t, t[:200])
      await pg.click("#hd-cw [data-cw-open]"); await wait(pg)
      await pg.click("[data-cw-action='0'] button[type=submit]"); await wait(pg,1000); t=await ev(TXT,"hd-cw")
      ok(who+"opening the conversation shows the messages", 'Conversation' in t and 'Where is my order?' in t and 'Customer' in t)
      await pg.click("[data-cw-action='1'] button[type=submit]"); await wait(pg,600)
      ok(who+"an empty reply is refused", 'Fill in body' in await ev(TXT,"hd-cw"))
      await pg.fill("[data-cw-action='1'] [name=p_body]","It leaves today."); await pg.click("[data-cw-action='1'] button[type=submit]"); await wait(pg,1000); t=await ev(TXT,"hd-cw")
      ok(who+"the reply shows in the conversation, history in plain words", 'It leaves today.' in t and 'Support' in t and 'Open the conversation' in t.split('History')[-1] and '00000000-0000' not in t)
      await pg.screenshot(path=f"{SHOTS}/helpdesk-staff-{name}-chat.png", full_page=True)
      await pg.click("#hd-cw [data-cw-back]"); await wait(pg); await pg.click("#hd-cw [data-cw-view='done']"); await wait(pg)
      ok(who+"once answered, the chat moves to Done", 'Kwame Buyer' in await ev(TXT,"hd-cw"))
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
    await b.close()
  for n,c,i in R: print(("PASS " if c else "FAIL ")+n+(" — "+i if i and not c else ""))
  print(f"{sum(1 for r in R if r[1])} of {len(R)} passed")
asyncio.run(main())
