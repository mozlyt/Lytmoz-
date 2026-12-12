# Browser checks for App 15 Helpdesk (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, json, os
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/helpdesk-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app15'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>(document.getElementById('hd-root')||{}).innerText||''"
CALLED="(n)=>__RPC.filter(c=>c[0]===n).map(c=>c[1])"
async def page(b,vp,dsf,pre=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e)))
  pg.on("dialog", native(errs)); await pg.add_init_script(auto_js('Client says customers cannot pay; losing sales.'))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate; who=name+" owner: "
      ok(who+"App 15 opens Helpdesk and keeps the old support screen", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"hd\"]')") and await ev("!!document.querySelector('#side-nav [data-go=\"messages\"]')"))
      await ev(GO,"hd"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(who+"figures for the last 30 days are shown", 'Active' in t and 'Overdue' in t and 'First reply (median)' in t and '1.5 h' in t and '75%' in t)
      ok(who+"tabs show counts", 'Inbox (3)' in t and 'Unassigned (1)' in t and 'Overdue (1)' in t and 'Escalated (1)' in t, t[:300].replace('\n',' | '))
      ok(who+"the overdue urgent ticket is first, with its new messages", t.find('Checkout page shows an error') < t.find('Can I change my plan?') and '2 new' in t and 'Overdue' in t)
      ok(who+"escalated and assigned tickets are marked", 'With managers' in t and 'Kofi Boateng' in t and 'Unassigned' in t)
      ok(who+"resolved tickets stay out of the inbox", 'Earlier support conversation' not in t)
      await pg.screenshot(path=f"{SHOTS}/app15-owner-{name}-inbox.png", full_page=False)
      await pg.click("[data-hd-view='done']"); await pg.wait_for_timeout(500)
      ok(who+"Done lists resolved tickets", 'Earlier support conversation' in await ev(TXT) and (await ev(CALLED,'hd_list'))[-1]['view_']=='done')
      await pg.fill("#hd-search [name=q]","gold coast"); await pg.click("#hd-search button"); await pg.wait_for_timeout(500)
      t=await ev(TXT); ok(who+"search from any tab looks through all tickets", (await ev(CALLED,'hd_list'))[-1]=={'view_':'all','q':'gold coast'} and 'Can I change my plan?' in t and 'Earlier support conversation' in t and 'Wants' not in t)
      await pg.fill("#hd-search [name=q]",""); await pg.click("#hd-search button"); await pg.click("[data-hd-view='inbox']"); await pg.wait_for_timeout(500)
      # log a phone request
      await pg.click("[data-hd-new]"); await pg.wait_for_timeout(400); await pg.click("#hd-new button[type=submit]"); await pg.wait_for_timeout(200)
      ok(who+"a phone request needs the client", 'Choose the client' in await ev(TXT) and not await ev(CALLED,'hd_open'))
      await pg.select_option("#hd-new [name=client]","c2"); await pg.fill("#hd-new [name=subject]","Wants a group booking page"); await pg.fill("#hd-new [name=details]","Called at 10:00; wants a page for group tours.")
      await pg.select_option("#hd-new [name=cat]","website"); await pg.click("#hd-new button[type=submit]"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(who+"logging it opens the new ticket with the details as a note", 'Wants a group booking page' in t and 'logged it for the client: Called at 10:00' in t and 'No messages on this ticket yet' in t)
      await pg.click("[data-hd-back]"); await pg.wait_for_timeout(500)
      # work the urgent ticket
      await pg.click("[data-hd-open='21']"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(who+"opening a ticket marks its messages read", (await ev(CALLED,'hd_seen'))[-1]['tid']==21)
      ok(who+"the conversation shows the client's messages and the reply target", 'Customers cannot pay.' in t and '4 h for urgent priority' in t and 'Not yet' in t)
      await pg.click("[data-hd-take]"); await pg.wait_for_timeout(500)
      ok(who+"Take it assigns the ticket to you", 'Mensah Augustus' in await ev(TXT) and (await ev(CALLED,'hd_assign'))[-1]['person']=='u1' and await ev("!!document.querySelector('[data-hd-drop]')"))
      await pg.click("#hd-reply button[data-then='waiting_client']"); await pg.wait_for_timeout(200)
      ok(who+"an empty reply is stopped", 'Write the reply first' in await ev(TXT) and not await ev(CALLED,'hd_reply'))
      await pg.fill("#hd-reply [name=text]","We found it: the payment plug-in expired. Can you try again now?")
      await pg.click("#hd-reply button[data-then='waiting_client']"); await pg.wait_for_timeout(700); t=await ev(TXT)
      c=(await ev(CALLED,'hd_reply'))[-1]
      ok(who+"Send and wait for client posts the reply and waits", c['then_']=='waiting_client' and 'Waiting on client' in t and 'payment plug-in expired' in t)
      await pg.screenshot(path=f"{SHOTS}/app15-owner-{name}-ticket.png", full_page=False)
      await pg.click("[data-hd-st='open']"); await pg.wait_for_timeout(500)
      await pg.click("[data-hd-resolve]"); await pg.wait_for_timeout(200); await pg.click("#hd-res button[type=submit]"); await pg.wait_for_timeout(200)
      ok(who+"resolving needs a short explanation", 'Say how it was resolved' in await ev(TXT))
      await pg.fill("#hd-res [name=note]","Renewed the payment plug-in licence."); await pg.click("#hd-res button[type=submit]"); await pg.wait_for_timeout(600); t=await ev(TXT)
      ok(who+"resolved with the resolution shown, and Close available to the owner", 'Resolved' in t and 'Renewed the payment plug-in licence.' in t and await ev("!!document.querySelector('[data-hd-st=closed]')"))
      await pg.click("[data-hd-st='closed']"); await pg.wait_for_timeout(600)
      ok(who+"a closed ticket has no reply box but can be reopened", 'Closed' in await ev(TXT) and not await ev("!!document.querySelector('#hd-reply')") and await ev("!!document.querySelector('[data-hd-st=open]')"))
      await pg.click("[data-hd-back]"); await pg.wait_for_timeout(500); await pg.click("[data-hd-open='22']"); await pg.wait_for_timeout(600)
      await pg.select_option("#hd-triage [name=prio]","urgent"); await pg.select_option("#hd-triage [name=cat]","account"); await pg.click("#hd-triage button"); await pg.wait_for_timeout(500)
      c=(await ev(CALLED,'hd_triage'))[-1]
      ok(who+"triage saves priority and category", c['priority_']=='urgent' and c['category_']=='account' and 'changed priority to Urgent' in await ev(TXT))
      await pg.select_option("#hd-assign [name=who]","s1"); await pg.click("#hd-assign button"); await pg.wait_for_timeout(500)
      ok(who+"the owner can move a ticket to someone else", (await ev(CALLED,'hd_assign'))[-1]['person']=='s1' and 'assigned it to Ama Mensah' in await ev(TXT))
      await pg.click("[data-hd-esc]"); await pg.wait_for_timeout(600)
      ok(who+"escalating again sends it to the owner, with the reason", 'With owner' in await ev(TXT) and 'escalated it to the owner: Client says customers cannot pay' in await ev(TXT) and not await ev("!!document.querySelector('[data-hd-esc]')"))
      await pg.fill("#hd-note [name=note]","Client prefers WhatsApp."); await pg.click("#hd-note button"); await pg.wait_for_timeout(500)
      ok(who+"internal notes go in the history", 'added a note: Client prefers WhatsApp.' in await ev(TXT))
      await pg.screenshot(path=f"{SHOTS}/app15-owner-{name}-triage.png", full_page=True)
      ok(who+"page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(who+"no page errors", not errs, errs[:2]); await ctx.close()
    # staff agent (support.reply)
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';"); ev=pg.evaluate
    ok("staff agent: one HQ menu with a Helpdesk entry", await ev("document.querySelectorAll('.hq-nav').length")==1 and await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.hd-staff');return !!b&&!b.hidden&&getComputedStyle(b).display!=='none'})()"))
    ok("staff agent: each menu button appears once", await ev("(()=>{var s=[].map.call(document.querySelectorAll('.hq-nav .nav-i'),b=>b.outerHTML);return s.length===new Set(s).size})()"))
    await pg.click(".hq-nav .nav-i.hd-staff"); await pg.wait_for_timeout(800); await pg.click("[data-hd-open='22']"); await pg.wait_for_timeout(600); t=await ev(TXT)
    ok("staff agent: can reply, no manager-only assignment list", await ev("!!document.querySelector('#hd-reply')") and not await ev("!!document.querySelector('#hd-assign')"))
    await pg.screenshot(path=f"{SHOTS}/app15-staff-phone-ticket.png", full_page=False)
    ok("staff agent: no page errors", not errs, errs[:2]); await ctx.close()
    # staff viewer (support.view only)
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';window.__HDVIEW=true;"); ev=pg.evaluate
    await pg.click(".hq-nav .nav-i.hd-staff"); await pg.wait_for_timeout(800); t=await ev(TXT)
    ok("staff viewer: no Log a phone request", 'Log a phone request' not in t)
    await pg.click("[data-hd-open='21']"); await pg.wait_for_timeout(600); t=await ev(TXT)
    ok("staff viewer: can read but not reply, take or change status", 'can read support but not reply' in t and not await ev("!!document.querySelector('#hd-reply,[data-hd-take],[data-hd-resolve],#hd-triage')"))
    ok("staff viewer: can still escalate and add notes", await ev("!!document.querySelector('[data-hd-esc]')") and await ev("!!document.querySelector('#hd-note')"))
    ok("staff viewer: no page errors", not errs, errs[:2]); await ctx.close()
    # staff without support access
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';window.__HDNONE=true;"); ev=pg.evaluate
    ok("staff without support access: no Helpdesk entry", await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.hd-staff');return !b||b.hidden||getComputedStyle(b).display==='none'})()"))
    await ctx.close()
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__HDERR=true;"); ev=pg.evaluate
    await ev(GO,"hd"); await pg.wait_for_timeout(800)
    ok("before the database update: explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-hd-retry]')"))
    await ctx.close(); await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:110])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
