# Browser checks: admin.html uses the shared Lytmoz dialogs (assets/lz-ui.js) instead of browser pop-ups.
# Stubbed data (owner-stub.js) plus a recorder of what would be saved. Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
ROOT=os.path.dirname(os.path.abspath(__file__))
OWNER=open(ROOT+'/owner-stub.js').read()
REC="""(function(){var oc=window.supabase.createClient;window.__W=[];window.supabase.createClient=function(){var c=oc.apply(this,arguments),of=c.from,orpc=c.rpc;
 c.from=function(t){var base=of.call(c,t);return new Proxy(base,{get:function(o,k){if(['update','delete','insert'].indexOf(k)>=0)return function(){__W.push([t,k,JSON.stringify(arguments[0]===undefined?null:arguments[0])]);return base[k].apply(base,arguments)};return o[k]}})};
 c.rpc=function(n,a){__W.push(['rpc',n,JSON.stringify(a||null)]);return orpc.apply(c,arguments)};return c}})();"""
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','dialogs'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=""):
  R.append((n,bool(c),i)); print(("PASS " if c else "FAIL ")+n+(" — "+str(i) if i and not c else ""), flush=True)
async def w(pg,ms=300): await pg.wait_for_timeout(ms)
DLG="(document.querySelector('.lz-dlg-wrap:not(.out) .lz-dlg')||{}).innerText||''"
TOASTS="(document.querySelector('.lz-toasts')||{}).innerText||''"
async def tap(pg,sel): await pg.evaluate("s=>document.querySelector(s).click()", sel)
async def inject(pg,html): await pg.evaluate("(h)=>{var d=document.createElement('div');d.id='tx';d.innerHTML=h;(document.getElementById('tx')||{remove(){}}).remove();document.body.appendChild(d)}",html)
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]; native=[]; who=name+": "
      pg.on("pageerror", lambda e: errs.append(str(e)))
      pg.on("dialog", lambda d: (native.append(d.type+':'+d.message), asyncio.ensure_future(d.dismiss())))
      await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
      await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=OWNER+"\n"+REC, content_type="application/javascript"))
      await pg.goto("http://localhost:8765/admin.html"); await w(pg,2500); ev=pg.evaluate
      ok(who+"the shared dialog system is loaded", await ev("!!(window.LZ&&LZ.ui&&LZ.ui.for)"))
      # ---- Billing: confirm a payment ----
      await inject(pg,'<button data-pay-ok="1">pay</button><button data-pay-no="1">no</button>')
      await tap(pg,"[data-pay-ok]"); await w(pg); t=await ev(DLG)
      ok(who+"payment: a Billing dialog that says what confirming does", 'Billing' in t and 'Confirm this payment?' in t and 'It counts toward the invoice.' in t and 'Confirm payment' in t, t)
      await pg.click("[data-lz-cancel]"); await w(pg)
      ok(who+"payment: Cancel saves nothing", not await ev("__W.filter(x=>x[0]==='payments').length"))
      await tap(pg,"[data-pay-ok]"); await w(pg); await pg.click("[data-lz-ok]"); await w(pg,600)
      ok(who+"payment: Confirm records it and says so", await ev("JSON.stringify(__W.filter(x=>x[0]==='payments'))")=='[["payments","update","{\\"status\\":\\"confirmed\\"}"]]' and 'Payment confirmed.' in await ev(TOASTS), await ev("JSON.stringify(__W)"))
      await tap(pg,"[data-pay-no]"); await w(pg)
      ok(who+"not received: marked as a dangerous action, focus on Cancel", await ev("!!document.querySelector('.lz-dlg.danger')") and await ev("document.activeElement.hasAttribute('data-lz-cancel')") and 'Mark not received' in await ev(DLG))
      await pg.click("[data-lz-ok]"); await w(pg,600)
      ok(who+"not received: recorded", await ev("__W.some(x=>x[0]==='payments'&&x[2].includes('rejected'))"))
      # ---- Work: approve and cancel ----
      await inject(pg,'<button data-wk-act="approve" data-id="3">ap</button><button data-wk-act="cancel" data-id="2">ca</button>')
      await tap(pg,"[data-wk-act=approve]"); await w(pg); t=await ev(DLG)
      ok(who+"work: approving asks first, in the Work app", 'Work' in t and 'Approve this work?' in t and 'Approve work' in t, t)
      await pg.keyboard.press("Escape"); await w(pg)
      ok(who+"work: Escape approves nothing", not await ev("__W.some(x=>x[1]==='work_act')"))
      await tap(pg,"[data-wk-act=approve]"); await w(pg); await pg.click("[data-lz-ok]"); await w(pg,600)
      ok(who+"work: approved", await ev("__W.some(x=>x[1]==='work_act'&&x[2].includes('approve'))") and 'Work approved' in await ev(TOASTS))
      await tap(pg,"[data-wk-act=cancel]"); await w(pg)
      ok(who+"work: cancelling a task is marked dangerous, with a Keep button", await ev("!!document.querySelector('.lz-dlg.danger')") and 'Keep the task' in await ev(DLG))
      await pg.click("[data-lz-cancel]"); await w(pg)
      ok(who+"work: keeping it cancels nothing", not await ev("__W.some(x=>x[1]==='work_act'&&x[2].includes('cancel'))"))
      # ---- Organization: delete a department (type its name) ----
      await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i[data-tab=\"company\"]');if(b)b.click()})()"); await w(pg,1500)
      await inject(pg,'<button data-co-del="1">del</button><button data-room-mute="s2" data-on="1">mute</button>')
      await tap(pg,"[data-co-del]"); await w(pg); t=await ev(DLG)
      ok(who+"department: names it and says what is deleted", 'Delete the Tech department?' in t and 'Its teams, their rooms' in t and 'Pending invitations to Tech are cancelled.' in t and 'This cannot be undone.' in t, t)
      ok(who+"department: the button waits for the name", await ev("document.querySelector('[data-lz-ok]').disabled"))
      await pg.fill(".lz-type input","Tech"); await w(pg,100)
      await pg.screenshot(path=f"{SHOTS}/admin-department-{name}.png")
      await pg.click("[data-lz-ok]"); await w(pg,600)
      ok(who+"department: deleted after typing its name", await ev("__W.some(x=>x[0]==='departments'&&x[1]==='delete')") and 'Tech deleted.' in await ev(TOASTS))
      # ---- Organization Room: stop someone posting ----
      await tap(pg,"[data-room-mute]"); await w(pg); t=await ev(DLG)
      ok(who+"room: names the person and the room", 'Organization Room' in t and 'Stop Kofi Boateng posting' in t, t)
      await pg.click("[data-lz-ok]"); await w(pg,600)
      ok(who+"room: recorded", await ev("__W.some(x=>x[1]==='org_mute'&&x[2].includes('\"on_\":true'))"))
      # ---- owner screens and Creative Hub ----
      await inject(pg,'<button data-own-act="approve" data-kind="payment" data-id="1">own</button><button data-own-unenrol="f1">unenrol</button><button data-ai-del>del</button>')
      await tap(pg,"[data-own-act]"); await w(pg); t=await ev(DLG)
      ok(who+"owner approvals: confirming a payment asks first, named for the owner screen", 'Owner Approvals' in t and 'Confirm this payment?' in t, t)
      await pg.click("[data-lz-cancel]"); await w(pg)
      await ev("(()=>{window.__UNENROL=0;var m=LZ.sb.auth.mfa,o=m.unenroll;m.unenroll=function(){__UNENROL++;return o?o.apply(m,arguments):Promise.resolve({data:{},error:null})}})()")
      await tap(pg,"[data-own-unenrol]"); await w(pg); t=await ev(DLG)
      ok(who+"sign-in security: removing an authenticator is a dangerous action that explains the risk", 'Sign-in security' in t and 'Remove this authenticator?' in t and 'password only' in t and await ev("!!document.querySelector('.lz-dlg.danger')"), t)
      await pg.click("[data-lz-cancel]"); await w(pg)
      ok(who+"sign-in security: Cancel removes nothing", await ev("__UNENROL")==0)
      await tap(pg,"[data-own-unenrol]"); await w(pg); await pg.click("[data-lz-ok]"); await w(pg,500)
      ok(who+"sign-in security: confirming calls the same removal as before", await ev("__UNENROL")==1)
      await tap(pg,"[data-ai-del]"); await w(pg); t=await ev(DLG)
      ok(who+"Creative Hub: deleting a prototype says it cannot be undone", 'Creative Hub' in t and 'Delete this prototype?' in t and 'This cannot be undone.' in t, t)
      await pg.click("[data-lz-cancel]"); await w(pg)
      ok(who+"Creative Hub: Cancel deletes nothing", not await ev("__W.some(x=>x[1]==='ai_build_delete')"))
      # ---- sign-out errors are Lytmoz notifications (only the pop-up line changed) ----
      await ev("(()=>{LZ.signOut=function(){return Promise.reject(new Error('Failed to fetch'))}})()")
      await ev("document.getElementById('logout').click()"); await w(pg,500)
      ok(who+"sign out failing: a Lytmoz error that says what happened", 'You were not signed out' in await ev(TOASTS) and 'Check your internet connection' in await ev(TOASTS))
      ok(who+"no browser pop-ups at all", not native, str(native))
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
    await b.close()
  for n,c,i in R: print(("PASS " if c else "FAIL ")+n+(" — "+i if i and not c else ""))
  print(f"{sum(1 for r in R if r[1])} of {len(R)} passed")
asyncio.run(main())
