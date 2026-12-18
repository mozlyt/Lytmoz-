# Browser checks: App 5 Recruitment and App 7 Appraisals. Owner on phone and desktop; HR (recruitment.manage +
# appraisals.manage); a manager who reviews her team and interviews; a staff member who interviews and is reviewed.
# Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/recruitment-appraisals-stub.js').read()
SHOT='docs/evidence/recruitment-appraisals'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
DLG="()=>{var d=document.querySelector('.lz-dlg');return d?d.innerText:''}"
async def page(b, vp, dsf, role=None, perms=None, rbrole=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if rbrole: await pg.add_init_script("window.__RBROLE='"+rbrole+"';")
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
      for k,no in (('recruitment',5),('appraisals',7)):
        ok(f"{name} owner: App {no} is a working tile on Home", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      await ev(GO,"recruitment"); await pg.wait_for_timeout(1200); t=await ev(TXT,'recruitment')
      ok(f"{name} owner: Recruitment opens on Overview with the pipeline", 'Open jobs' in t and 'Pipeline' in t and 'Offers out' in t, t[:250])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-recruitment.png", full_page=True)
      await ev(CLICK,'[data-panel="recruitment"] [data-rc-tab="candidates"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'recruitment')
      ok(f"{name} owner: Candidates lists each person with stage and score; removed ones show no details", 'Akua Asante' in t and 'Efua Mensah' in t and 'score 4.5/5' in t and 'Removed after 12 months' in t, t[:300])
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"recruitment\"] [data-rc-act=\"view\"]')].find(x=>x.closest('tr,.lzf-row')&&x.closest('tr,.lzf-row').textContent.includes('Efua'));b&&b.click()}"); await pg.wait_for_selector('.lz-dlg', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: Details shows the interview panel and both scorecards", 'Strong yes' in d and 'Calm and skilled' in d, d[:300])
      await close_dialog(pg)
      await ev("()=>{var b=[...document.querySelectorAll('[data-panel=\"recruitment\"] [data-rc-act=\"stage\"]')].find(x=>x.dataset.to==='offer');b&&b.click()}"); await dialog_submit(pg,{'note':'GH₵3,000 a month, start 4 Jan'})
      call=await ev(LAST,'rc_stage'); ok(f"{name} owner: Move to Offer sends the offer note", call and call[1].get('stage_')=='offer' and 'GH₵3,000' in call[1].get('note_',''), call)
      await ev(CLICK,'[data-panel="recruitment"] [data-rc-act="edit"]'); await dialog_submit(pg,{'name':'Kojo Danso','phone':'0240000009','email':'kojo@example.com','source':'walk_in'})
      call=await ev(LAST,'rc_candidate_save'); ok(f"{name} owner: + Candidate saves name, contact and source for the open job", call and call[1].get('name_')=='Kojo Danso' and call[1].get('source_')=='walk_in' and call[1].get('job_id_'), call)
      await ev(CLICK,'[data-panel="recruitment"] [data-rc-act="interview"]'); await dialog_submit(pg,{'mins':'30'})
      call=await ev(LAST,'rc_interview_add'); ok(f"{name} owner: Interview books a slot with an interviewer and a free video link", call and call[1].get('minutes_')==30 and len(call[1].get('interviewers_'))==1 and call[1].get('video_')=='jitsi', call)
      # Appraisals
      await ev(GO,"appraisals"); await pg.wait_for_timeout(1200); t=await ev(TXT,'appraisals')
      ok(f"{name} owner: Appraisals opens on Overview with the cycle and average rating", 'Second half 2026' in t and 'Average rating' in t and '4.0' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-appraisals.png", full_page=True)
      await ev(CLICK,'[data-panel="appraisals"] [data-apr-tab="all"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'appraisals')
      ok(f"{name} owner: All reviews shows each person, status and facts", 'Sena Staff' in t and 'complete' in t and 'Tasks done 1' in t, t[:300])
      await ev(CLICK,'[data-panel="appraisals"] [data-apr-tab="overview"]'); await pg.wait_for_timeout(300)
      await ev(CLICK,'[data-panel="appraisals"] [data-apr-act="cycle"]'); await dialog_submit(pg,{'name':'First half 2027'})
      call=await ev(LAST,'apr_cycle_save'); ok(f"{name} owner: + Review cycle saves name and dates", call and call[1].get('name_')=='First half 2027' and call[1].get('self_due_') and call[1].get('manager_due_'), call)
      ok(f"{name} owner: every screen fits the width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # Manager Abla: interviewer + reviewer
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'manager'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      ok(f"{name} manager: My reviews and My interviews are in her workspace", await ev("!!document.querySelector('.ws-b[data-go=\"appraisals\"]')&&!!document.querySelector('.ws-b[data-go=\"recruitment\"]')"))
      await ev(CLICK,'.ws-b[data-go="appraisals"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'appraisals')
      ok(f"{name} manager: she has a 'Reviews I write' tab with Kwesi waiting", 'Reviews I write' in t and 'Kwesi Staff' in t, t[:300])
      await ev(CLICK,'[data-panel="appraisals"] [data-apr-act="manager"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG)
      ok(f"{name} manager: the review form shows his self-review and the facts", 'Sold 300 units' in d and 'Facts:' in d, d[:300])
      await dialog_submit(pg,{'st':'Excellent seller, trains others well','im':'Keep transport receipts in order','rt':'5','g1':'Open the Kumasi stall','m1':'Stall selling by March'})
      call=await ev(LAST,'apr_manager_submit'); ok(f"{name} manager: the review is sent with rating and goal", call and call[1].get('rating_')==5 and call[1].get('goals_')[0]['goal']=='Open the Kumasi stall', call)
      await pg.screenshot(path=f"{SHOT}/{name}-manager-appraisals.png", full_page=True)
      ok(f"{name} manager: no page errors", not errs, errs[:2]); await ctx.close()
      # Staff Sena: interviewer with a scorecard due; her own review to read
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'staff'); ev=pg.evaluate
      await pg.wait_for_timeout(600)
      await ev(CLICK,'.ws-b[data-go="recruitment"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'recruitment')
      ok(f"{name} staff: My interviews shows only her candidates, with no + Candidate", 'My interviews' in t and 'Akua Asante' in t and 'Removed after' not in t and await ev("!document.querySelector('[data-panel=\"recruitment\"] [data-rc-act=\"edit\"]')"), t[:300])
      await ev(CLICK,'[data-panel="recruitment"] [data-rc-act="score"]'); await dialog_submit(pg,{'skills':'4','exp':'3','att':'5','com':'4','rec':'yes','comment':'Friendly, needs training'})
      call=await ev(LAST,'rc_score'); ok(f"{name} staff: she sends her scorecard", call and call[1].get('attitude_')==5 and call[1].get('recommendation_')=='yes', call)
      await pg.screenshot(path=f"{SHOT}/{name}-staff-interviews.png", full_page=True)
      await ev(CLICK,'.ws-b[data-go="appraisals"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'appraisals')
      ok(f"{name} staff: My reviews shows her complete review with rating 4", 'My reviews' in t and '4 / 5' in t and 'All reviews' not in t, t[:300])
      await ev(CLICK,'[data-panel="appraisals"] [data-apr-act="view"]'); await pg.wait_for_selector('.lz-dlg', timeout=4000); d=await ev(DLG)
      ok(f"{name} staff: reading it shows the manager's words, goals and her acknowledgement", 'Punctuality needs work' in d and 'Hot-stone course' in d and 'Acknowledged' in d, d[:300])
      await close_dialog(pg)
      ok(f"{name} staff: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
