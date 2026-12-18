# Wave 1 browser checks: Apps 54 Employees & Contracts, 55 Attendance & Shifts, 56 Learning & Skills, 71 Notifications Center.
# Owner and staff, phone and desktop. Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/wave1-stub.js').read()
SHOT='docs/evidence/wave1'
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
PANEL="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
APPS=[('employees','Employees & Contracts','Senior Web Developer',54),('attendance','Attendance & Shifts','Team register',55),('learning','Learning & Skills','Client data protection',56),('notifications','Notifications Center','Notifications',71)]
async def page(b, vp, dsf, role=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(1000)
      for key,label,needle,no in APPS:
        ok(f"{name} owner: App {no} {label} is a working tile on Home (not Planned)", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", key))
      for key,label,needle,no in APPS:
        await ev(GO,key); await pg.wait_for_timeout(1200); t=await ev(PANEL,key)
        ok(f"{name} owner: {label} opens and shows its data", needle in t and 'Active staff access is required' not in t, t[:120].replace('\n',' | '))
        await pg.screenshot(path=f"{SHOT}/w1-{name}-owner-{key}.png", full_page=False)
        ok(f"{name} owner: {label} fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      ctx,pg,errs=await page(b,vp,dsf,'staff'); ev=pg.evaluate
      for key,label,needle,no in APPS:
        ok(f"{name} staff: every staff member has {label} in their workspace", await ev("(k)=>!!document.querySelector('.ws-b[data-go=\"'+k+'\"]')", key))
      for key,label,needle,no in [('attendance','Attendance & Shifts','My attendance',55),('learning','Learning & Skills','Client data protection',56)]:
        await ev("(k)=>document.querySelector('.ws-b[data-go=\"'+k+'\"]').click()", key); await pg.wait_for_timeout(1200); t=await ev(PANEL,key)
        ok(f"{name} staff: {label} shows their own record", needle in t, t[:120].replace('\n',' | '))
      await ev("document.querySelector('.ws-b[data-go=\"employees\"]').click()"); await pg.wait_for_timeout(1200); t=await ev(PANEL,'employees')
      ok(f"{name} staff: Employees & Contracts shows their own record without pay", 'Senior Web Developer' in t and '3000' not in t and '3,000' not in t, t[:160].replace('\n',' | '))
      await pg.screenshot(path=f"{SHOT}/w1-{name}-staff-employees.png", full_page=False)
      ok(f"{name} staff: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
