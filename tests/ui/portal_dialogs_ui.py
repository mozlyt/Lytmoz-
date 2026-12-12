# Browser checks: the client portal uses the shared Lytmoz dialogs instead of browser pop-ups.
# A signed-in client stand-in (client-stub.js). Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
ROOT=os.path.dirname(os.path.abspath(__file__))
STUB=open(ROOT+'/client-stub.js').read()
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
      ctx=await b.new_context(viewport=vp,device_scale_factor=dsf,service_workers="block"); pg=await ctx.new_page(); errs=[]; native=[]; who=name+" portal: "
      pg.on("pageerror", lambda e: errs.append(str(e)))
      pg.on("dialog", lambda d: (native.append(d.type+':'+d.message), asyncio.ensure_future(d.dismiss())))
      await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
      await pg.route("**/formsubmit.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
      await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=STUB, content_type="application/javascript"))
      await pg.goto("http://localhost:8765/portal.html"); await w(pg,2500); ev=pg.evaluate
      ok(who+"the shared dialog system is loaded", await ev("!!(window.LZ&&LZ.ui&&LZ.ui.for)"))
      # ---- log out on every device ----
      await tap(pg,"#logout-all"); await w(pg); t=await ev(DLG)
      ok(who+"log out everywhere: explains it signs out every device", 'Your account' in t and 'Log out on every device?' in t and 'including this one' in t and 'Log out everywhere' in t, t)
      await pg.click("[data-lz-cancel]"); await w(pg)
      ok(who+"cancel: nobody is signed out", not await ev("__W.some(x=>x[1]==='signOut')"))
      await tap(pg,"#logout-all"); await w(pg)
      await pg.click("[data-lz-ok]"); await w(pg,2500)
      ok(who+"confirm: the same global sign-out as before, then the page reloads", await ev("sessionStorage.getItem('__signout')")=='{"scope":"global"}', await ev("sessionStorage.getItem('__signout')"))
      await pg.goto("http://localhost:8765/portal.html"); await w(pg,2500)
      # ---- close account ----
      await tap(pg,"#close-account"); await w(pg); t=await ev(DLG)
      ok(who+"close account: marked dangerous, says nothing is deleted before we confirm", await ev("!!document.querySelector('.lz-dlg.danger')") and 'contact you to confirm' in t and 'Keep my account' in t, t)
      await pg.screenshot(path=f"{SHOTS}/portal-close-account-{name}.png")
      await pg.click("[data-lz-cancel]"); await w(pg)
      ok(who+"keep: no request sent", not await ev("__W.some(x=>x[0]==='messages')"))
      await tap(pg,"#close-account"); await w(pg); await pg.click("[data-lz-ok]"); await w(pg,500)
      ok(who+"send: the closure request goes to Lytmoz", await ev("__W.some(x=>x[0]==='messages'&&x[2].includes('Account closure request'))"))
      # ---- delete a file ----
      await inject(pg,'<button data-del-file="31" data-path="c1/contract.pdf" data-name="contract.pdf">del</button><button data-open-file="c1/contract.pdf">open</button>')
      await tap(pg,"[data-del-file]"); await w(pg); t=await ev(DLG)
      ok(who+"delete file: names the file, says it cannot be undone", 'Files' in t and 'Delete contract.pdf?' in t and 'This cannot be undone.' in t, t)
      await pg.click("[data-lz-ok]"); await w(pg,600)
      ok(who+"delete file: removed from storage and the list", await ev("__W.some(x=>x[0]==='storage'&&x[1]==='remove')") and await ev("__W.some(x=>x[0]==='client_files'&&x[1]==='delete')") and 'File deleted.' in await ev(TOASTS))
      await tap(pg,"[data-open-file]"); await w(pg,600)
      ok(who+"a file that will not open: a Lytmoz error in plain words", 'The file could not be opened' in await ev(TOASTS) and 'Check your internet connection' in await ev(TOASTS))
      # ---- password reset link (only the pop-up changed; the same updateUser call) ----
      await ev("(()=>{__FIRE_AUTH('PASSWORD_RECOVERY')})()"); await w(pg); t=await ev(DLG)
      ok(who+"an open error notice never covers the dialog's buttons", await ev("(()=>{var b=document.querySelector('[data-lz-ok]').getBoundingClientRect();var el=document.elementFromPoint(b.x+b.width/2,b.y+b.height/2);return !!el&&!!el.closest('[data-lz-ok]')})()"))
      ok(who+"password reset: a Lytmoz form, not a browser prompt", 'Choose a new password' in t and await ev("document.querySelector('.lz-dlg [name=pw]').type")=='password')
      await pg.fill(".lz-dlg [name=pw]","short")
      await pg.click("[data-lz-ok]"); await w(pg)
      ok(who+"password reset: too short is refused in words", 'at least 8 characters' in await ev(DLG) and not await ev("__W.some(x=>x[1]==='updateUser')"))
      await pg.screenshot(path=f"{SHOTS}/portal-password-{name}.png")
      await pg.fill(".lz-dlg [name=pw]","a-long-new-password"); await pg.click("[data-lz-ok]"); await w(pg,600)
      ok(who+"password reset: saved with the same call", await ev("JSON.stringify(__W.filter(x=>x[1]==='updateUser'))")=='[["auth","updateUser","[\\"password\\"]"]]' and 'Password changed.' in await ev(TOASTS))
      ok(who+"no browser pop-ups at all", not native, str(native))
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
    await b.close()
  print(f"{sum(1 for r in R if r[1])} of {len(R)} passed")
asyncio.run(main())
