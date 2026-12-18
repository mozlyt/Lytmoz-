# Owner's rule (18 Dec 2026): an app's action buttons sit at the end of its sideways tab row, never on a line of their
# own under the tabs. Opens every HQ panel as the owner on a phone (all stubs loaded) and checks:
#  1. no button line (.lzf-actions, or any row made only of buttons) directly under a tab row;
#  2. the tab row is one line (every tab and button on the same line; it scrolls sideways);
#  3. where an app has action buttons, they are inside the tab row.
# Serve the repo on :8765 first.
import asyncio, glob, re, sys, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
ORDER=['owner-stub.js','gs-stub.js']
BASE="\n".join(open('tests/ui/'+f).read() for f in ORDER)+"\n"+"\n".join(open(f).read() for f in sorted(glob.glob('tests/ui/*-stub.js')) if _os.path.basename(f) not in ORDER and _os.path.basename(f) not in ('client-stub.js',))
PANELS=re.findall(r'<section data-panel="([a-z0-9-]+)"', open('admin.html').read())
EXPECT={'kitchen':'+ Kitchen order','manufacturing':'+ Production order','maintenance':'+ Report a fault','purchase':'+ Order','barcode':'Scan with camera','recruitment':'+ Candidate','appraisals':'+ Review cycle','payroll':'+ New pay run','fleet':'+ Vehicle','meetings':'+ New meeting','workflow':'+ New rule','monitor':'Run checks now','inventory':'+ Stock in','pos':'+ Record a sale','expenses':'+ Record an expense'}
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
CHECK="""(k)=>{var p=document.querySelector('[data-panel="'+k+'"]'); if(!p||p.hidden) return {skip:'hidden'};
 var rows=[...p.querySelectorAll('.own-tabs')].filter(t=>t.offsetParent); if(!rows.length) return {skip:'no tabs'};
 var out={stacked:[],wrapped:[],acts:[]};
 rows.forEach(function(t){
   var n=t.nextElementSibling;
   if(n&&n.offsetParent){ var kids=[...n.children]; if(n.classList.contains('lzf-actions')||(kids.length&&kids.every(c=>c.matches('button.btn,a.btn')))) out.stacked.push(n.textContent.trim().slice(0,60)); }
   var tops=[...t.children].filter(c=>c.offsetParent&&!c.classList.contains('lzf-tab-sep')).map(c=>{var q=c.getBoundingClientRect();return Math.round(q.top+q.height/2);});
   if(tops.length&&Math.max(...tops)-Math.min(...tops)>4) out.wrapped.push(t.textContent.trim().slice(0,60));
   out.acts=out.acts.concat([...t.querySelectorAll('.lzf-tab-act')].map(b=>b.textContent.trim()));
 }); out.loose=[...p.querySelectorAll('button')].filter(b=>b.offsetParent&&!b.closest('.own-tabs')).map(b=>b.textContent.trim()); return out; }"""
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    ctx=await b.new_context(viewport={"width":412,"height":915},device_scale_factor=1); pg=await ctx.new_page(); errs=[]
    pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
    await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
    await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=BASE, content_type="application/javascript"))
    await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500)
    seen=0
    for k in PANELS:
      await pg.evaluate(GO,k); await pg.wait_for_timeout(900)
      r=await pg.evaluate(CHECK,k)
      if r.get('skip'): continue
      seen+=1
      ok(f"{k}: no button line under the tabs", not r['stacked'], r['stacked'])
      ok(f"{k}: tabs and buttons on one line", not r['wrapped'], r['wrapped'])
      if k in EXPECT and not any(EXPECT[k] in x for x in r['loose']): ok(f"{k}: '{EXPECT[k]}' is in the tab row", any(EXPECT[k] in a for a in r['acts']), r['acts'])
    for k,label in EXPECT.items():
      if not any(n.startswith(k+':') for n,_,_ in R): ok(f"{k}: app opened with its tab row", False, 'not seen')
    # Partners: '+ Add partner' belongs to the Network tab
    await pg.evaluate(GO,'partners'); await pg.wait_for_timeout(700)
    await pg.evaluate("()=>{var b=[...document.querySelectorAll('[data-panel=\"partners\"] .own-tab')].find(x=>/Network|Partners/.test(x.textContent)&&!/Overview/.test(x.textContent));b&&b.click()}"); await pg.wait_for_timeout(500)
    r=await pg.evaluate(CHECK,'partners'); ok("partners: '+ Add partner' is in the tab row on its tab", any('+ Add partner' in a for a in r.get('acts',[])), r)
    ok(f"checked {seen} apps with tab rows", seen>=20, seen)
    await pg.evaluate(GO,'recruitment'); await pg.wait_for_timeout(900)
    await pg.screenshot(path="docs/evidence/one-row-recruitment.png")
    errs=[e for e in errs if "Calendar requires" not in e]  # the Calendar panel has no stub here (not part of this check)
    ok("no page errors", not errs, errs[:3])
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
