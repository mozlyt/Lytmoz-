# Browser checks: App 75 Audit & Compliance, App 74 Security & Access Control, App 77 System Monitoring.
# Owner on phone and desktop; a staff member holding the audit capability; one holding the security capability.
# Serve the repo on :8765 first.
import asyncio, json, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
BASE=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+open('tests/ui/audit-security-monitor-stub.js').read()
SHOT='docs/evidence/audit-security-monitor'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
async def page(b, vp, dsf, role=None, perms=None, amrole=None):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if amrole: await pg.add_init_script("window.__AMROLE='"+amrole+"';")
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
      for k,no in (('security',74),('audit',75),('monitor',77)):
        ok(f"{name} owner: App {no} is a working tile on Home", await ev("(k)=>!!document.querySelector('.hl-app[data-go=\"'+k+'\"]:not(.planned)')", k))
      # 75 Audit
      await ev(GO,"audit"); await pg.wait_for_timeout(1200); t=await ev(TXT,'audit')
      ok(f"{name} owner: Audit opens on Overview with figures and where activity happened", 'Refused in 7 days' in t and 'Governance & security' in t and 'Latest records' in t, t[:250])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-audit.png", full_page=True)
      await ev(CLICK,'[data-panel="audit"] [data-au-tab="search"]'); await pg.wait_for_timeout(300)
      ok(f"{name} owner: Search starts empty with dates, app, person and result filters", await ev("()=>{var f=document.querySelector('[data-au-form]');return !!(f&&f.from&&f.to&&f.source&&f.actor&&f.outcome&&f.q)}"))
      await ev("()=>{var f=document.querySelector('[data-au-form]');f.source.value='gov';f.q.value='sign out';f.requestSubmit()}"); await pg.wait_for_timeout(800)
      call=await ev(LAST,'au_search'); ok(f"{name} owner: Search sends the chosen app and words", call and call[1].get('source_')=='gov' and call[1].get('q')=='sign out', call)
      t=await ev(TXT,'audit')
      ok(f"{name} owner: results show the refused attempt, without the secret", 'sessions.revoke' in t and 'denied' in t and 'SECRET' not in t, t[:300])
      ok(f"{name} owner: the owner also sees owner records in the list of apps", await ev("()=>!![...document.querySelectorAll('[data-au-form] select[name=source] option')].find(o=>o.value==='owner')"))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-audit-search.png", full_page=True)
      await ev(CLICK,'[data-panel="audit"] [data-lzf-share="au-results"]'); await pg.wait_for_timeout(500)
      call=await ev(LAST,'au_export_note'); ok(f"{name} owner: downloading results is recorded", call and call[1].get('filters_',{}).get('source')=='gov', call)
      # 74 Security
      await ev(GO,"security"); await pg.wait_for_timeout(1200); t=await ev(TXT,'security')
      ok(f"{name} owner: Security opens on Overview: refused attempts and sensitive access ending", 'Refused in 24 hours' in t and 'Sensitive access ends: Kwesi Staff' in t and 'tried to sign out the owner' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/{name}-owner-security.png", full_page=True)
      await ev(CLICK,'[data-panel="security"] [data-sc-tab="access"]'); await pg.wait_for_timeout(300); t=await ev(TXT,'security')
      ok(f"{name} owner: Who has access lists people and their sensitive keys", 'Kwesi Staff' in t and 'expenses.approve' in t and 'everything (owner)' in t, t[:300])
      await ev(CLICK,'[data-panel="security"] [data-sc-tab="ending"]'); await pg.wait_for_timeout(300)
      await ev(CLICK,'[data-panel="security"] [data-sc-act="endgrant"]'); await dialog_submit(pg,{'why':'No longer needed'})
      call=await ev(LAST,'gov_end_grant'); ok(f"{name} owner: End now uses the governance engine with a reason", call and call[1].get('why')=='No longer needed' and call[1].get('gid'), call)
      await ev(CLICK,'[data-panel="security"] [data-sc-act="endrole"]'); await dialog_submit(pg,{'why':'Handover done'})
      call=await ev(LAST,'gov_revoke_admin'); ok(f"{name} owner: Remove admin role uses the governance engine", call and call[1].get('why')=='Handover done', call)
      await ev(CLICK,'[data-panel="security"] [data-sc-tab="sessions"]'); await pg.wait_for_timeout(800); t=await ev(TXT,'security')
      ok(f"{name} owner: Sessions lists devices; the owner's own row has no sign-out button", 'Safari on iPhone' in t and await ev("document.querySelectorAll('[data-panel=\"security\"] [data-sc-act=\"signout\"]').length===1"), t[:200])
      await ev(CLICK,'[data-panel="security"] [data-sc-act="signout"]'); await dialog_submit(pg,{'why':'Lost phone'})
      call=await ev(LAST,'gov_revoke_sessions'); ok(f"{name} owner: Sign out everywhere names the person and the reason", call and call[1].get('target','').endswith('b3') and call[1].get('why')=='Lost phone', call)
      # 77 Monitoring
      await ev(GO,"monitor"); await pg.wait_for_timeout(1200); t=await ev(TXT,'monitor')
      ok(f"{name} owner: Monitoring shows each check, the two failing ones first in Needs you", 'Failing: Website' in t and 'Failing: Sign-in service' in t and 'Database protection' in t, t[:300])
      ok(f"{name} owner: opening Monitoring collects waiting answers first", await ev("(window.__RPC||[]).some(x=>x[0]==='mo_collect')"))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-monitor.png", full_page=True)
      await ev(CLICK,'[data-panel="monitor"] [data-mo-run]'); await pg.wait_for_timeout(7500)
      dev=await ev(LAST,'mo_browser'); run=await ev(LAST,'mo_run')
      ok(f"{name} owner: Run checks now saves this device's three checks and runs the server checks", dev and [c['key'] for c in dev[1]['checks_']]==['b_signin','b_database','b_website'] and run and run[1].get('source_')=='manual', [dev, run])
      await ev(CLICK,'[data-panel="monitor"] [data-mo-tab="history"]'); await pg.wait_for_timeout(300)
      ok(f"{name} owner: Last 30 days shows a 30-day strip per check", await ev("()=>{var g=document.querySelector('[data-panel=\"monitor\"] [role=img]');return !!g&&g.children.length===30}"))
      ok(f"{name} owner: every screen fits the width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(f"{name} owner: no browser pop-ups and no page errors", not errs, errs[:2]); await ctx.close()
      # Staff member holding the audit capability
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'audit'); ev=pg.evaluate
      await pg.wait_for_timeout(500)
      ok(f"{name} audit holder: Audit is in the workspace; Security and Monitoring are not", await ev("!!document.querySelector('.ws-b[data-go=\"audit\"]')&&!document.querySelector('.ws-b[data-go=\"security\"]')&&!document.querySelector('.ws-b[data-go=\"monitor\"]')"))
      await ev(CLICK,'.ws-b[data-go="audit"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'audit')
      ok(f"{name} audit holder: Audit opens and says owner records are not shown", 'Latest records' in t and 'not shown to you' in t, t[:200])
      await ev(CLICK,'[data-panel="audit"] [data-au-tab="search"]'); await pg.wait_for_timeout(300)
      ok(f"{name} audit holder: owner records are not offered", await ev("()=>![...document.querySelectorAll('[data-au-form] select[name=source] option')].find(o=>o.value==='owner')"))
      ok(f"{name} audit holder: no page errors", not errs, errs[:2]); await ctx.close()
      # Staff member holding the security capability
      ctx,pg,errs=await page(b,vp,dsf,'staff',[],'security'); ev=pg.evaluate
      await pg.wait_for_timeout(500)
      ok(f"{name} security holder: Security, Monitoring and Audit are in the workspace", await ev("['security','monitor','audit'].every(k=>!!document.querySelector('.ws-b[data-go=\"'+k+'\"]'))"))
      await ev(CLICK,'.ws-b[data-go="security"]'); await pg.wait_for_timeout(1200); t=await ev(TXT,'security')
      ok(f"{name} security holder: Security opens for them", 'Open sessions' in t, t[:200])
      await ev(CLICK,'[data-panel="security"] [data-sc-tab="ending"]'); await pg.wait_for_timeout(300)
      ok(f"{name} security holder: only the owner sees Remove on admin roles", await ev("!document.querySelector('[data-panel=\"security\"] [data-sc-act=\"endrole\"]')"))
      await pg.screenshot(path=f"{SHOT}/{name}-security-holder.png", full_page=True)
      ok(f"{name} security holder: no page errors", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
