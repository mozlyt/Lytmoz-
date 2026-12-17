# Sync layer browser checks: My Day on the staff workspace, and notifications that open the right app.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/sync-stub.js').read()
SHOT='docs/evidence/sync'
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
      pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
      await pg.add_init_script("window.__ROLE='staff';")
      await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
      await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
      await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(3000); ev=pg.evaluate
      t=await ev("(document.getElementById('wsx-myday')||{}).innerText||''")
      ok(f"{name} staff: My Day appears at the top of the workspace", 'My day' in t, t[:120].replace('\n',' | '))
      ok(f"{name} staff: My Day shows today's shift and that they have not checked in", 'Front desk' in t and 'Not checked in yet' in t)
      ok(f"{name} staff: My Day counts work waiting from every app", all(x in t for x in ['Connected work','Tickets','Tasks']) and '\n2' in t or 'Tasks\n2' in t, t[:300].replace('\n',' | '))
      ok(f"{name} staff: My Day lists what is next", all(x in t for x in ['Next up','Order #1','Weekly team call','Customer care basics']))
      await pg.screenshot(path=f"{SHOT}/sync-{name}-my-day.png", full_page=False)
      await pg.click("#wsx-myday .own-card[data-go='learning']"); await pg.wait_for_timeout(1200)
      ok(f"{name} staff: tapping Training opens Learning & Skills", await ev("!document.querySelector('[data-panel=\"learning\"]').hidden"))
      await ev("document.querySelector('.ws-b[data-go=\"notifications\"]').click()"); await pg.wait_for_timeout(1200)
      t=await ev("document.querySelector('[data-panel=\"notifications\"]').innerText")
      ok(f"{name} staff: the inbox lists the work notifications", 'Ticket assigned: Site is down' in t and 'Training assigned: Customer care basics' in t)
      n=await ev("document.querySelectorAll('[data-panel=\"notifications\"] [data-go]').length")
      ok(f"{name} staff: linked notifications have an Open button", n>=4, n)
      await pg.screenshot(path=f"{SHOT}/sync-{name}-inbox.png", full_page=False)
      await ev("[...document.querySelectorAll('[data-panel=\"notifications\"] article')].find(a=>a.innerText.includes('Shift scheduled')).querySelector('[data-go]').click()"); await pg.wait_for_timeout(1200)
      ok(f"{name} staff: Open on a shift notification opens Attendance & Shifts", await ev("!document.querySelector('[data-panel=\"attendance\"]').hidden"))
      ok(f"{name} staff: page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"))
      ok(f"{name} staff: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
