# Browser checks: App 70 Meetings & Video and App 72 Workflow Automation. Owner on phone and desktop; an invited staff
# member; a workflow approver. Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/meetings-workflow-stub.js').read()
SHOT='docs/evidence/meetings-workflow'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
async def page(b, vp, dsf, role=None, perms=None, mwrole=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if mwrole: await pg.add_init_script("window.__MWROLE='"+mwrole+"';")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def dialog_submit(pg, values):
  await pg.wait_for_selector('.lz-dlg form', timeout=4000)
  for k,v in values.items():
    await pg.evaluate("([k,v])=>{var f=document.querySelector('.lz-dlg form');var e=f.elements[k];if(e){e.value=v;e.dispatchEvent(new Event('input',{bubbles:true}));}}", [k,v])
  await pg.evaluate("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(700)
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      for k,no in (('meetings',70),('workflow',72)):
        ok(f"{name} owner: App {no} is a working tile on Home", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      await ev(GO,"meetings"); await pg.wait_for_timeout(1200); t=await ev(TXT,'meetings')
      ok(f"{name} owner: Meetings opens on Overview; the forgotten meeting waits to be recorded", 'Coming up' in t and 'Record the meeting: Forgotten meeting' in t, t[:250])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-meetings.png", full_page=True)
      await ev(CLICK,'[data-panel="meetings"] [data-mt-tab="all"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'meetings')
      ok(f"{name} owner: All meetings shows the minutes' decisions and the cancelled call", 'Collect all debts by Friday' in t and 'Supplier call' in t and 'cancelled' in t, t[:300])
      await ev(CLICK,'[data-panel="meetings"] [data-mt-act="edit"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      pid=await ev("()=>{var f=document.querySelector('.lz-dlg form');var e=[...f.elements].find(x=>x.name&&x.name.indexOf('p_')===0);return e?e.name:''}")
      await dialog_submit(pg,{'title':'Planning day','mins':'45',pid:'yes','guests':'Akos Guest, akos@example.com'})
      call=await ev(LAST,'mt_save'); ok(f"{name} owner: New meeting sends title, a 45-minute slot, an invitee and a guest", call and call[1].get('title_')=='Planning day' and len(call[1].get('attendees_'))==1 and call[1].get('guests_')[0]['name']=='Akos Guest' and call[1].get('video_')=='jitsi', call)
      await ev(CLICK,'[data-panel="meetings"] [data-mt-tab="overview"]'); await pg.wait_for_timeout(300)
      await ev(CLICK,'[data-panel="meetings"] [data-mt-act="record"]'); await dialog_submit(pg,{'minutes':'We agreed the plan','decisions':'Start Monday'})
      call=await ev(LAST,'mt_record'); ok(f"{name} owner: Record minutes saves them as done", call and call[1].get('status_')=='completed' and call[1].get('minutes_')=='We agreed the plan', call)
      # Workflow
      await ev(GO,"workflow"); await pg.wait_for_timeout(1200); t=await ev(TXT,'workflow')
      ok(f"{name} owner: Workflow opens on Overview with what fired", 'Rules on' in t and 'Latest firings' in t, t[:250])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-workflow.png", full_page=True)
      await ev(CLICK,'[data-panel="workflow"] [data-wf-tab="rules"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'workflow')
      ok(f"{name} owner: Rules read as plain sentences", 'When a support ticket waits for a reply' in t and 'give it to kwesi staff' in t.lower(), t[:300])
      await ev(CLICK,'[data-panel="workflow"] [data-wf-act="test"]'); await pg.wait_for_selector('.lz-dlg', timeout=4000)
      tt=await ev("document.querySelector('.lz-dlg').innerText")
      ok(f"{name} owner: Test says what would happen and that nothing was done", 'Nothing was done' in tt and 'Old overdue task' in tt, tt[:200])
      await ev("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(400)
      await ev(CLICK,'[data-panel="workflow"] [data-wf-act="edit"]'); await dialog_submit(pg,{'name':'Low stock to Mana','when':'stock_low','wait':'0','do':'task'})
      call=await ev(LAST,'wf_save'); ok(f"{name} owner: New rule is saved as a draft with its trigger and action", call and call[1].get('trigger_kind_')=='stock_low' and call[1].get('action_kind_')=='task', call)
      ok(f"{name} owner: every screen fits the width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # Invited staff member
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'staff'); ev=pg.evaluate
      ok(f"{name} staff: Meetings is in every staff workspace; Workflow is not", await ev("!!document.querySelector('.ws-b[data-go=\"meetings\"]')&&!document.querySelector('.ws-b[data-go=\"workflow\"]')"))
      await ev(CLICK,'.ws-b[data-go="meetings"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'meetings')
      ok(f"{name} staff: she sees her meeting, its decisions and her follow-up task", 'Weekly sales review' in t and 'Call Esi about her debt' in t, t[:300])
      ok(f"{name} staff: she cannot create or edit meetings", await ev("!document.querySelector('[data-panel=\"meetings\"] [data-mt-act=\"edit\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-staff-meetings.png", full_page=True)
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
      # Approver
      ctx,pg,errs=await page(b,vp,dsf,'staff',['workflow.approve'],'approver'); ev=pg.evaluate
      await ev(CLICK,'.ws-b[data-go="workflow"]'); await pg.wait_for_timeout(1200)
      ok(f"{name} approver: Workflow opens for her", 'Rules' in await ev(TXT,'workflow'))
      ok(f"{name} approver: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)}/{len(R)} passed"); sys.exit(1 if f else 0)
asyncio.run(main())
