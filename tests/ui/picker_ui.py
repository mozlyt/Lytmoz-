# Browser checks for the Lytmoz picker (assets/lz-ui.js): every dropdown opens the Lytmoz list, not the phone's own.
# Phone runs use a touch screen (taps); desktop runs use a mouse and the keyboard. Serve the repo on :8765 first.
import asyncio, os
from playwright.async_api import async_playwright
ROOT=os.path.dirname(os.path.abspath(__file__))
OWNER=open(ROOT+'/owner-stub.js').read()
SHOTS=os.path.join(ROOT,'..','..','docs','evidence','picker'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=""):
  R.append((n,bool(c),i)); print(("PASS " if c else "FAIL ")+n+(" — "+str(i) if i and not c else ""), flush=True)
async def w(pg,ms=250): await pg.wait_for_timeout(ms)
OPEN="document.querySelectorAll('.lz-pick-wrap:not(.out)').length"
LAB='''<div class="wrap stack" id="lab" style="padding:20px">
<label>Position<select id="pos"><option>Board Chair</option><option selected>Board Member</option><option disabled>Board Secretary</option><option value="">Another position…</option></select></label>
<label>Country <span class="lz-opt">· where they live</span><select id="cty">'''+''.join(f'<option value="c{i}">{n}</option>' for i,n in enumerate(['Ghana','Nigeria','Kenya','Togo','Benin','Senegal','Ivory Coast','Liberia','Sierra Leone','Gambia','Mali']))+'''</select></label>
<select id="grp" aria-label="Status"><optgroup label="Open"><option>New</option><option>In progress</option></optgroup><optgroup label="Closed"><option>Done</option></optgroup></select>
<select id="nat" data-native><option>a</option><option>b</option></select>
<select id="off" disabled><option>x</option></select>
<div id="later"></div><button id="after" class="btn">after</button></div>'''
async def lab(b,name,vp,touch):
  ctx=await b.new_context(viewport=vp,device_scale_factor=2 if touch else 1,has_touch=touch,is_mobile=touch); pg=await ctx.new_page(); errs=[]; who=name+": "; ev=pg.evaluate
  pg.on("pageerror", lambda e: errs.append(str(e)))
  await pg.goto("http://localhost:8765/tests/ui/dialog-lab.html"); await w(pg,500)
  await ev("h=>{document.body.insertAdjacentHTML('beforeend',h);window.CH=[];window.NAT=[];document.addEventListener('change',e=>CH.push(e.target.id+'='+e.target.value));['pointerdown','mousedown','click'].forEach(t=>window.addEventListener(t,e=>{if(e.target.tagName==='SELECT')NAT.push(t+':'+e.defaultPrevented)}))}", LAB)
  act=(lambda s: pg.tap(s)) if touch else (lambda s: pg.click(s))
  await act("#pos"); await w(pg)
  ok(who+"tapping a dropdown opens the Lytmoz list", await ev(OPEN)==1)
  nat=await ev("NAT")  # a touch opens the native list from the touch press; a mouse from mousedown (its pointerdown must stay, or no mousedown follows)
  need=['pointerdown','click'] if touch else ['mousedown']  # with a mouse the list is already open over the field when the button is released
  ok(who+"the browser's own list is held back ("+' and '.join(need)+" on the field are stopped)", all((t+':true') in nat for t in need) and 'mousedown:false' not in nat, nat)
  t=await ev("document.querySelector('.lz-pick').innerText")
  ok(who+"titled with the field's label and lists every choice", t.startswith('Position') and all(x in t for x in ['Board Chair','Board Member','Board Secretary','Another position…']), t)
  ok(who+"the current choice is marked", await ev("(b=>b&&b.textContent.trim()==='Board Member'&&b.getAttribute('aria-selected')==='true')(document.querySelector('.lz-pick-o.on'))"))
  ok(who+"a choice that is not allowed is shown but cannot be picked", await ev("[...document.querySelectorAll('.lz-pick-o')].find(b=>b.textContent.includes('Secretary')).disabled"))
  ok(who+"it is a labelled modal list", await ev("(d=>d.getAttribute('role')==='dialog'&&d.getAttribute('aria-modal')==='true'&&!!document.querySelector('.lz-pick-list[role=listbox] [role=option]'))(document.querySelector('.lz-pick'))"))
  box=await ev("(r=>({left:r.left,width:r.width,bottom:r.bottom}))(document.querySelector('.lz-pick').getBoundingClientRect())")
  if touch: ok(who+"a sheet across the bottom of the phone", box['left']==0 and abs(box['width']-vp['width'])<2 and abs(box['bottom']-vp['height'])<2, str(box))
  else: ok(who+"a centred panel on a wide screen", box['width']<=422, str(box))
  await pg.screenshot(path=f"{SHOTS}/lab-{name}.png")
  await act(".lz-pick-o:has-text('Another position')"); await w(pg)
  ok(who+"picking a choice sets it, tells the page once, and closes", await ev("document.getElementById('pos').value")=='' and await ev("CH.join()")=='pos=' and await ev(OPEN)==0, await ev("CH.join()"))
  ok(who+"focus returns to the dropdown", await ev("document.activeElement.id")=='pos')
  await act("#pos"); await w(pg); await act(".lz-pick-o:has-text('Another position')"); await w(pg)
  ok(who+"picking the same choice again changes nothing", await ev("CH.length")==1)
  await act("#pos"); await w(pg); await act("[data-lz-cancel]"); await w(pg)
  ok(who+"Cancel closes without changing it", await ev(OPEN)==0 and await ev("CH.length")==1)
  if not touch:
    await pg.click("#pos"); await w(pg); await pg.mouse.click(5,5); await w(pg)
    ok(who+"clicking outside closes it", await ev(OPEN)==0)
  # long list: search
  await act("#cty"); await w(pg)
  ok(who+"a long list has a search box", await ev("!!document.querySelector('.lz-pick-find')"))
  ok(who+"title leaves out the hint after the ·", (await ev("document.querySelector('.lz-pick-title').textContent"))=='Country')
  await pg.fill(".lz-pick-find","ger"); await w(pg,150)
  ok(who+"search narrows the list", await ev("[...document.querySelectorAll('.lz-pick-o')].filter(b=>!b.closest('li').hidden).map(b=>b.textContent.trim()).join()")=='Nigeria')
  await pg.screenshot(path=f"{SHOTS}/search-{name}.png")
  await pg.fill(".lz-pick-find","zzz"); await w(pg,150)
  ok(who+"says when nothing matches", await ev("!document.querySelector('.lz-pick-none').hidden"))
  await pg.fill(".lz-pick-find","nig"); await pg.keyboard.press("Enter"); await w(pg)
  ok(who+"Enter picks the only match", await ev("document.getElementById('cty').value")=='c1')
  # groups
  await act("#grp"); await w(pg)
  ok(who+"groups keep their headings; aria-label is the title", await ev("[...document.querySelectorAll('.lz-pick-grp')].map(g=>g.textContent).join()")=='Open,Closed' and await ev("document.querySelector('.lz-pick-title').textContent")=='Status')
  await pg.keyboard.press("Escape"); await w(pg)
  ok(who+"Escape closes it", await ev(OPEN)==0)
  # opt-out and disabled
  await act("#nat"); await w(pg)
  ok(who+"a dropdown marked data-native is left alone", await ev(OPEN)==0)
  await pg.evaluate("document.getElementById('off').dispatchEvent(new MouseEvent('mousedown',{bubbles:true}))"); await w(pg)
  ok(who+"a disabled dropdown does not open", await ev(OPEN)==0)
  # dropdowns added later
  await ev("document.getElementById('later').innerHTML='<label>Priority<select id=\"pri\"><option>Low</option><option>High</option></select></label>'")
  await act("#pri"); await w(pg)
  ok(who+"dropdowns added after the page loads use it too", await ev(OPEN)==1 and await ev("document.querySelector('.lz-pick-title').textContent")=='Priority')
  await act(".lz-pick-o:has-text('High')"); await w(pg)
  ok(who+"(and the choice is kept)", await ev("document.getElementById('pri').value")=='High')
  if not touch:
    await pg.focus("#pos"); await pg.keyboard.press("Enter"); await w(pg)
    ok(who+"keyboard: Enter on a dropdown opens the list, focus on the current choice", await ev(OPEN)==1 and await ev("document.activeElement.classList.contains('on')"))
    await pg.keyboard.press("Home"); await pg.keyboard.press("Enter"); await w(pg)
    ok(who+"keyboard: Home then Enter picks the first", await ev("document.getElementById('pos').value")=='Board Chair' and await ev("document.activeElement.id")=='pos')
    await pg.keyboard.press("Alt+ArrowDown"); await w(pg); await pg.keyboard.press("ArrowDown"); await pg.keyboard.press("ArrowDown")
    ok(who+"keyboard: arrows skip the choice that is not allowed", (await ev("document.activeElement.textContent")).strip()=='Another position…')
    for _ in range(4): await pg.keyboard.press("Tab")
    ok(who+"keyboard: Tab stays inside the list", await ev("!!document.activeElement.closest('.lz-pick')"))
    await pg.keyboard.press("Escape"); await w(pg)
  ok(who+"no page errors", not errs, errs)
  await ctx.close()
async def admin(b):
  for name,vp,touch in (("phone",{"width":412,"height":915},True),("desktop",{"width":1366,"height":900},False)):
    ctx=await b.new_context(viewport=vp,device_scale_factor=2 if touch else 1,has_touch=touch,is_mobile=touch); pg=await ctx.new_page(); errs=[]; who="admin "+name+": "; ev=pg.evaluate
    pg.on("pageerror", lambda e: errs.append(str(e)))
    await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
    await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=OWNER, content_type="application/javascript"))
    await pg.goto("http://localhost:8765/admin.html"); await w(pg,2500)
    await ev("(()=>{var d=document.createElement('button');d.dataset.go='co:board';d.id='gob';document.body.appendChild(d);d.click()})()"); await w(pg,1500)
    sel="form[data-pos-new=board] select[name=preset]"
    if await pg.locator(sel).count()==0: ok(who+"the Board 'Add a position' form is on screen", False, await ev("document.getElementById('co-view')&&document.getElementById('co-view').innerText.slice(0,300)")); await ctx.close(); continue
    await pg.locator(sel).scroll_into_view_if_needed()
    if touch: await pg.tap(sel)
    else: await pg.click(sel)
    await w(pg,400); t=await ev("(document.querySelector('.lz-pick')||{}).innerText||''")
    ok(who+"Board of Directors › Position opens the Lytmoz list (the one in your screenshot)", t.startswith('Position') and 'Another position…' in t, t)
    await pg.screenshot(path=f"{SHOTS}/admin-board-{name}.png")
    await pg.click(".lz-pick-o:has-text('Another position')") if not touch else await pg.tap(".lz-pick-o:has-text('Another position')"); await w(pg)
    ok(who+"the form keeps the choice", await ev(f"document.querySelector('{sel}').value")=='')
    n=await ev("document.querySelectorAll('select').length")
    ok(who+"no dropdown on the page has opted out", await ev("[...document.querySelectorAll('select')].every(s=>!s.hasAttribute('data-native'))"), n)
    ok(who+"no page errors", not errs, errs)
    await ctx.close()
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    await lab(b,"phone",{"width":390,"height":844},True)
    await lab(b,"desktop",{"width":1366,"height":900},False)
    await admin(b)
    await b.close()
  f=[r for r in R if not r[1]]; print(f"\n{len(R)-len(f)}/{len(R)} passed"); raise SystemExit(1 if f else 0)
asyncio.run(main())
