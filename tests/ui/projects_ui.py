# Browser checks for App 10 Projects board (stubbed data, no network). Serve the repo on :8765 first.
import asyncio, json, os
from playwright.async_api import async_playwright
import sys, os as _os; sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import auto_js, native
ROOT=os.path.dirname(os.path.abspath(__file__))
BASE=open(ROOT+'/owner-stub.js').read()+"\n"+open(ROOT+'/projects-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','app10')
os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="()=>{var r=document.getElementById('pt-root');if(!r)return '';return r.innerText+' '+[].map.call(r.querySelectorAll('.lzf-more dl'),function(d){return d.textContent}).join(' ')}"
async def page(b,vp,dsf,pre=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs)); await pg.add_init_script(auto_js('Checked and done'))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      ok(name+": App 10 in the side menu opens the Projects board first", await ev("!!document.querySelector('#side-nav .dm-a[data-go=\"pt\"]')"))
      await ev(GO,"pt"); await pg.wait_for_timeout(900); t=await ev(TXT)
      ok(name+": board lists projects with owner, client and task counts", 'Bakery website' in t and 'Owner: Ama Mensah' in t and '2 open' in t and '1 overdue' in t, t[:90].replace('\n',' | '))
      ok(name+": overdue project is marked", 'Overdue since' in t)
      await pg.screenshot(path=f"{SHOTS}/app10-{name}-board.png", full_page=False)
      await pg.fill("#pt-q","tours"); await pg.wait_for_timeout(300)
      ok(name+": search filters", await ev("document.querySelectorAll('[data-pt-open]').length")==1)
      await pg.fill("#pt-q",""); await pg.click("[data-pt-f='completed']"); await pg.wait_for_timeout(200)
      ok(name+": status filter shows an empty result message", 'No projects match' in await ev(TXT))
      await pg.click("[data-pt-f='open']"); await pg.click("[data-pt-new]"); await pg.wait_for_timeout(200)
      await pg.fill("#pt-form [name=name]","x"); await pg.click("#pt-form button[type=submit]"); await pg.wait_for_timeout(200)
      ok(name+": short name is stopped before saving", 'Give the project a name' in await ev(TXT) and not await ev("__RPC.some(c=>c[0]==='pt_save')"))
      await pg.fill("#pt-form [name=name]","Church website"); await pg.select_option("#pt-form [name=client]","c2"); await pg.select_option("#pt-form [name=owner]","s2")
      await pg.fill("#pt-form [name=due]","2027-03-31"); await pg.click("#pt-form button[type=submit]"); await pg.wait_for_timeout(800)
      c=await ev("__RPC.filter(c=>c[0]==='pt_save').map(c=>c[1])"); t=await ev(TXT)
      ok(name+": create sends pt_save and opens the new project", c and c[-1]['pid'] is None and c[-1]['client_']=='c2' and c[-1]['owner_']=='s2' and 'Church website' in t and 'Kofi Boateng' in t, json.dumps(c[-1:])[:110])
      await pg.screenshot(path=f"{SHOTS}/app10-{name}-new-project.png", full_page=False)
      await pg.click("[data-pt-back]"); await pg.wait_for_timeout(600); await pg.click("[data-pt-open='1']"); await pg.wait_for_timeout(800); t=await ev(TXT)
      ok(name+": detail shows tasks and history", 'Build home page' in t and 'Waiting for review' in t and 'created the project' in t)
      ok(name+": overdue task is marked", 'overdue' in t)
      await pg.screenshot(path=f"{SHOTS}/app10-{name}-detail.png", full_page=True)
      await pg.click("[data-pt-edit]"); await pg.wait_for_timeout(200); await pg.fill("#pt-form [name=name]","Bakery website v2"); await pg.select_option("#pt-form [name=status]","on_hold")
      await pg.click("#pt-form button[type=submit]"); await pg.wait_for_timeout(700); t=await ev(TXT)
      ok(name+": edit saves and history shows who changed what", 'Bakery website v2' in t and 'changed the status from Active to On hold' in t and 'edited the name' in t)
      await ev("window.__SAVEERR=true"); await pg.click("[data-pt-edit]"); await pg.wait_for_timeout(200); await pg.select_option("#pt-form [name=status]","completed"); await pg.click("#pt-form button[type=submit]"); await pg.wait_for_timeout(600)
      ok(name+": a database refusal is shown on the form", 'Finish or cancel the open tasks' in await ev(TXT)); await ev("window.__SAVEERR=false"); await pg.click("[data-pt-cancel]")
      await pg.evaluate("document.querySelector('#pt-root details').open=true"); await pg.fill("#pt-task [name=title]","Gallery page"); await pg.select_option("#pt-task [name=who]","s2")
      await pg.click("#pt-task button[type=submit]"); await pg.wait_for_timeout(700)
      c=await ev("__RPC.filter(c=>c[0]==='work_assign').map(c=>c[1])")
      ok(name+": add task sends work_assign with the project", c and c[-1]['project_']==1 and c[-1]['title_']=='Gallery page' and 'Gallery page' in await ev(TXT), json.dumps(c[-1:])[:110])
      await ev("window.__ASSIGNERR=true"); await pg.evaluate("document.querySelector('#pt-root details').open=true"); await pg.fill("#pt-task [name=title]","Not allowed"); await pg.select_option("#pt-task [name=who]","s1"); await pg.click("#pt-task button[type=submit]"); await pg.wait_for_timeout(600)
      ok(name+": a refused assignment is explained", 'You cannot assign work to this person' in await ev(TXT)); await ev("window.__ASSIGNERR=false")
      await pg.click("[data-pt-act='cancel'][data-id='12']"); await pg.wait_for_timeout(600)
      c=await ev("__RPC.filter(c=>c[0]==='work_act').map(c=>c[1])")
      ok(name+": cancel a task sends work_act with the reason", c and c[-1]['act']=='cancel' and c[-1]['note']=='Checked and done', json.dumps(c[-1:]))
      await pg.fill("#pt-note [name=text]","Client approved the colours"); await pg.click("#pt-note button"); await pg.wait_for_timeout(600)
      ok(name+": note appears in history", 'added a note: Client approved the colours' in await ev(TXT))
      ok(name+": page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      await ev(GO,"projects"); await pg.wait_for_timeout(600)
      ok(name+": existing Clients & projects screen still opens", await ev("!document.querySelector('[data-panel=\"projects\"]').hidden"))
      ok(name+": no page errors", not errs, errs[:2]); await ctx.close()
    # staff view: accountable owner, approve a submitted task
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__ROLE='staff';"); ev=pg.evaluate
    await pg.wait_for_timeout(800)
    vis=await ev("(()=>{var b=document.querySelector('.hq-nav .nav-i.pt-staff');return !!b && !b.hidden && getComputedStyle(b).display!=='none'})()")
    ok("staff: Projects entry shows for a staff member with a project", vis)
    await pg.click(".hq-nav .nav-i.pt-staff"); await pg.wait_for_timeout(800); t=await ev(TXT)
    ok("staff: sees only their projects, no New project button", 'Bakery website' in t and 'Tours booking app' not in t and not await ev("!!document.querySelector('[data-pt-new]')"))
    await pg.click("[data-pt-open='1']"); await pg.wait_for_timeout(700)
    ok("staff: accountable owner can edit but has no owner/client pickers", await ev("(()=>{document.querySelector('[data-pt-edit]').click();return !document.querySelector('#pt-form [name=client]') && document.querySelector('#pt-form [name=owner]').type==='hidden'})()"))
    await pg.click("[data-pt-cancel]")
    await pg.click("[data-pt-act='approve'][data-id='11']"); await pg.wait_for_timeout(600)
    ok("staff: reviewer approves a submitted task", "moved \"Build home page\" to Done" in await ev(TXT))
    await pg.screenshot(path=f"{SHOTS}/app10-staff-phone-detail.png", full_page=False)
    ok("staff: no page errors", not errs, errs[:2]); await ctx.close()
    # before the database update: explains instead of failing
    ctx,pg,errs=await page(b,{"width":412,"height":915},2,"window.__PTERR=true;"); ev=pg.evaluate
    await ev(GO,"pt"); await pg.wait_for_timeout(800)
    ok("before the database update: board explains and offers retry", 'needs its database update' in await ev(TXT) and await ev("!!document.querySelector('[data-pt-retry]')"))
    await ctx.close(); await b.close()
try: asyncio.run(main())
finally:
  for n,c,i in R: print("PASS" if c else "FAIL", n, "|", str(i)[:110])
  print("%d of %d passed"%(sum(1 for r in R if r[1]),len(R)))
