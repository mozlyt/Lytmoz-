# Browser checks: App 43 Documents and App 37 Sign, in HQ (owner; a staff member asked to sign) and in the client portal.
# Data comes from the real database functions (tests/ui/documents-stub.js). Serve the repo on :8765 first.
import asyncio, json, sys, hashlib, os as _os
from playwright.async_api import async_playwright
sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from lz_auto import native
DOCS=open('tests/ui/documents-stub.js').read()
ADMIN=open('tests/ui/owner-stub.js').read()+"\n"+open('tests/ui/gs-stub.js').read()+"\n"+DOCS
PORTAL=open('tests/ui/client-stub.js').read()+"\n"+DOCS
SHOT='docs/evidence/documents-sign'
_os.makedirs(SHOT, exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');return p&&!p.hidden?p.textContent:''}"
CLICK="(s)=>{var e=document.querySelector(s);if(!e)return false;e.click();return true}"
LAST="(n)=>(window.__RPC||[]).filter(x=>x[0]===n).pop()||null"
DLG="()=>{var d=document.querySelector('.lz-dlg-wrap:not(.out) .lz-dlg');return d?d.innerText:''}"
ROWBTN="([p,t,a])=>{var r=[...document.querySelectorAll('[data-panel=\"'+p+'\"] .lzf-row')].find(x=>x.querySelector('summary').textContent.includes(t));if(!r)return 'no row';var b=r.querySelector(a);if(!b)return 'no button';r.open=true;b.click();return 'ok'}"
HAS="([p,t,a])=>{var r=[...document.querySelectorAll('[data-panel=\"'+p+'\"] .lzf-row')].find(x=>x.querySelector('summary').textContent.includes(t));return !!(r&&r.querySelector(a))}"
ONEROW="(k)=>{var p=document.querySelector('[data-panel=\"'+k+'\"]');var t=p&&p.querySelector('.lzf-tabs,.own-tabs');if(!t)return 'no tabs';if(p.querySelector('.lzf-actions'))return 'stacked';var ys=[...t.children].filter(c=>!c.classList.contains('lzf-tab-sep')&&c.offsetParent).map(c=>Math.round(c.getBoundingClientRect().top+c.offsetHeight/2));return ys.every(y=>Math.abs(y-ys[0])<6)?'ok':'wrapped'}"
FIELDS="()=>{var f=document.querySelector('.lz-dlg form');return f?[...f.elements].map(e=>e.name).filter(Boolean):[]}"
OPTS="(n)=>{var e=document.querySelector('.lz-dlg form').elements[n];return e?[...e.options].map(o=>o.textContent):[]}"
LEAVE=hashlib.sha256(b'Leave form test file').hexdigest()
HANDBOOK=hashlib.sha256(b'Staff handbook test file').hexdigest()
UPLOAD=b'%PDF-1.4 test upload for Documents'
async def page(b, vp, dsf, url, stub, role=None, perms=None, dcrole=None, bad=False):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf,service_workers="block"); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e))); pg.on("dialog", native(errs))
  if role: await pg.add_init_script("window.__ROLE='"+role+"';")
  if perms is not None: await pg.add_init_script("window.__PERMS="+json.dumps(perms)+";")
  if dcrole: await pg.add_init_script("window.__DCROLE='"+dcrole+"';")
  if bad: await pg.add_init_script("window.__DCBAD=true;")
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/formsubmit.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=stub, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/"+url); await pg.wait_for_timeout(2500)
  return ctx, pg, errs
async def dialog_submit(pg, values):
  await pg.wait_for_selector('.lz-dlg form', timeout=4000)
  for k,v in values.items():
    await pg.evaluate("([k,v])=>{var f=document.querySelector('.lz-dlg form');var e=f.elements[k];if(e){e.value=v;e.dispatchEvent(new Event('input',{bubbles:true}));}}", [k,v])
  await pg.evaluate("()=>document.querySelector('.lz-dlg form').requestSubmit()"); await pg.wait_for_timeout(800)
async def draw(pg):
  box=await pg.evaluate("()=>{var r=document.querySelector('[data-sg-canvas]').getBoundingClientRect();return [r.left,r.top,r.width,r.height]}")
  x,y,w,h=box; await pg.mouse.move(x+w*0.1,y+h*0.6); await pg.mouse.down()
  for i in range(1,25): await pg.mouse.move(x+w*(0.1+i*0.03), y+h*(0.6-0.3*((i%6)/6)))
  await pg.mouse.up()
async def sign_flow(pg, ctx, who, name, typed):
  # The pad: refuses to sign before the document is opened; opening downloads it and checks the fingerprint.
  ok(f"{name} {who}: the pad shows the title, reference, sender and that it is not a certified signature", 'Leave form for December' in await pg.evaluate(DLG) and 'SG-0004' in await pg.evaluate(DLG) and 'Mana Manager' in await pg.evaluate(DLG) and 'not a certified electronic signature' in await pg.evaluate(DLG), (await pg.evaluate(DLG))[:300])
  await pg.evaluate("()=>document.querySelector('.sg-pad form').requestSubmit()"); await pg.wait_for_timeout(300)
  ok(f"{name} {who}: signing before opening the document is refused", 'Open the document first' in await pg.evaluate("()=>document.querySelector('.sg-pad .lz-dlg-err').textContent"))
  async with ctx.expect_page() as pop:
    await pg.click('[data-sg-open]')
  p2=await pop.value; await pg.wait_for_timeout(900)
  fp=await pg.evaluate("()=>document.querySelector('[data-sg-fp]').textContent")
  ok(f"{name} {who}: opening the document checks its fingerprint against the one sent", 'the same file that was sent' in fp and LEAVE[:8] in fp, fp)
  ok(f"{name} {who}: the document opens in a new tab", p2.url.startswith('blob:'), p2.url); await p2.close()
  await pg.fill('.sg-pad input[name="name"]', typed)
  await pg.evaluate("()=>document.querySelector('.sg-pad form').requestSubmit()"); await pg.wait_for_timeout(300)
  ok(f"{name} {who}: a drawn signature is needed", 'Draw your signature' in await pg.evaluate("()=>document.querySelector('.sg-pad .lz-dlg-err').textContent"))
  await draw(pg)
  await pg.evaluate("()=>document.querySelector('.sg-pad form').requestSubmit()"); await pg.wait_for_timeout(300)
  ok(f"{name} {who}: ticking I agree is needed", 'I agree' in await pg.evaluate("()=>document.querySelector('.sg-pad .lz-dlg-err').textContent"))
  await pg.screenshot(path=f"{SHOT}/{name}-{who}-sign-pad.png", full_page=False)
  await pg.check('.sg-pad input[name="agree"]')
  await pg.evaluate("()=>document.querySelector('.sg-pad form').requestSubmit()"); await pg.wait_for_timeout(900)
  call=await pg.evaluate(LAST,'sg_sign'); a=call and call[1] or {}
  ok(f"{name} {who}: Sign sends the typed name, the drawn signature and the fingerprint the browser worked out", a.get('typed_name_')==typed and a.get('hash_seen_')==LEAVE and str(a.get('signature_','')).startswith('M') and ' L' in a.get('signature_','') and len(a.get('signature_',''))<30000, str(a)[:300])
  ok(f"{name} {who}: the pad closes after signing", not await pg.evaluate("!!document.querySelector('.sg-pad')"))
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(executable_path="/usr/bin/google-chrome",args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("desktop",{"width":1366,"height":900},1)):
      # ================================================================ owner
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN); ev=pg.evaluate
      await ev(GO,"home"); await pg.wait_for_timeout(800)
      ok(f"{name} owner: Apps 43 and 37 are working tiles on Home", await ev("!!document.querySelector('.hl-app[data-go=\"documents\"]:not(.planned)')&&!!document.querySelector('.hl-app[data-go=\"sign\"]:not(.planned)')"))
      await ev(GO,"documents"); await pg.wait_for_timeout(1200); t=await ev(TXT,'documents')
      ok(f"{name} owner: Files shows figures and every folder, the owner's own included", 'Storage used' in t and 'Policies' in t and 'Spa SOPs' in t and 'Board' in t and 'Owner only' in t, t[:400])
      ok(f"{name} owner: the signed handbook and the leave form out for signature are labelled", 'Staff handbook' in t and 'signed' in t and 'out for signature' in t, t[:600])
      ok(f"{name} owner: tabs and buttons share one sideways line", await ev(ONEROW,'documents')=='ok', await ev(ONEROW,'documents'))
      ok(f"{name} owner: a locked document offers no new version and no bin", not await ev(HAS,['documents','Leave form','[data-dc-act="version"]']) and not await ev(HAS,['documents','Leave form','[data-dc-act="bin"]']) and await ev(HAS,['documents','Leave form','[data-dc-act="open"]']))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-files.png", full_page=True)
      async with ctx.expect_page() as pop:
        await ev(ROWBTN,['documents','Staff handbook','[data-dc-act="open"]'])
      p2=await pop.value; await pg.wait_for_timeout(600); await p2.close()
      call=await ev(LAST,'dc_open'); st=await ev("()=>(window.__STORE||[]).filter(x=>x[0]==='signed').pop()")
      ok(f"{name} owner: Open records the opening and opens a 5-minute private link", bool(call) and bool(st) and st[1]=='hq-documents' and st[3]==300, [call,st])
      # upload
      async with pg.expect_file_chooser() as fc:
        await ev(CLICK,'[data-panel="documents"] [data-dc-act="upload"]')
      ch=await fc.value; await ch.set_files({'name':'Cleaning rota.pdf','mimeType':'application/pdf','buffer':UPLOAD}); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      d=await ev(DLG); lo=await ev(OPTS,'l')
      ok(f"{name} owner: upload asks title, folder and link, with suppliers to link to", 'Upload Cleaning rota.pdf' in d and any('Supplier: Accra Paper Supplies' in o for o in lo) and any(o.startswith('Staff: ') for o in lo), [d[:200], lo[:6]])
      fo=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.fo.options].find(x=>/Spa SOPs/.test(x.textContent));return o&&o.value}")
      sup=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.l.options].find(x=>/Accra Paper/.test(x.textContent));return o&&o.value}")
      await dialog_submit(pg,{'t':'Cleaning rota','fo':fo,'l':sup}); await pg.wait_for_timeout(600)
      s1=await ev(LAST,'dc_upload_start'); up=await ev("()=>(window.__STORE||[]).filter(x=>x[0]==='upload').pop()"); s2=await ev(LAST,'dc_upload_done')
      ok(f"{name} owner: upload starts with the folder, title, size and link", s1 and s1[1].get('folder_')==int(fo) and s1[1].get('title_')=='Cleaning rota' and s1[1].get('size_')==len(UPLOAD) and s1[1].get('link_type_')=='supplier', s1)
      ok(f"{name} owner: the file goes to private storage without overwriting", up and up[1]=='hq-documents' and up[2]=='f/900/1/Cleaning_rota.pdf' and up[4] is False, up)
      ok(f"{name} owner: finishing sends the file's real SHA-256", s2 and s2[1].get('version_')==901 and s2[1].get('sha256_')==hashlib.sha256(UPLOAD).hexdigest(), s2)
      # folder
      await ev(CLICK,'[data-panel="documents"] [data-dc-act="folder"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      ok(f"{name} owner: a new folder can be all staff, chosen departments or owner only", await ev(OPTS,'a')==['All staff','Chosen departments','Owner only'], await ev(OPTS,'a'))
      dep=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.d0.options].find(x=>/Test Spa/.test(x.textContent));return o&&o.value}")
      await dialog_submit(pg,{'n':'Spa contracts','a':'departments','d0':dep})
      call=await ev(LAST,'dc_folder_save'); ok(f"{name} owner: the folder is saved for the chosen department", call and call[1].get('name_')=='Spa contracts' and call[1].get('access_')=='departments' and call[1].get('departments_')==[int(dep)], call)
      # bin
      await ev(CLICK,'[data-panel="documents"] [data-dc-tab="bin"]'); await pg.wait_for_timeout(400); t=await ev(TXT,'documents')
      ok(f"{name} owner: the bin shows the old price list and that it is due to be emptied", 'Old price list' in t and 'have been in the bin 30 days' in t, t[:300])
      await ev(ROWBTN,['documents','Old price list','[data-dc-act="restore"]']); await pg.wait_for_timeout(500)
      call=await ev(LAST,'dc_bin'); ok(f"{name} owner: Restore brings it back", call and call[1].get('restore_') is True, call)
      await ev(CLICK,'[data-panel="documents"] [data-dc-act="purge"]'); await pg.wait_for_selector('.lz-dlg form', timeout=4000); d=await ev(DLG)
      ok(f"{name} owner: emptying the bin says it cannot be undone and the record stays", 'cannot be undone' in d and 'record and history stay' in d, d[:300])
      await dialog_submit(pg,{}); await pg.wait_for_timeout(500)
      order=[x[0] for x in await ev("()=>window.__RPC")]; rm=await ev("()=>(window.__STORE||[]).filter(x=>x[0]==='remove').pop()")
      ok(f"{name} owner: the files are removed from storage between the two steps", 'dc_purge_start' in order and 'dc_purge_done' in order and order.index('dc_purge_start')<order.index('dc_purge_done') and rm and rm[2]==['f/old/1/prices-2025.pdf'], [order[-4:], rm])
      await ev(CLICK,'[data-panel="documents"] [data-dc-tab="history"]'); await pg.wait_for_timeout(400); t=await ev(TXT,'documents')
      ok(f"{name} owner: History lists who did what", 'Uploaded' in t and 'Sent to sign' in t and 'Opened' in t, t[:300])
      # send to sign from a file
      await ev(CLICK,'[data-panel="documents"] [data-dc-tab="files"]'); await pg.wait_for_timeout(400)
      await ev(ROWBTN,['documents','Staff handbook','[data-dc-act="send"]']); await pg.wait_for_selector('.lz-dlg form', timeout=4000)
      fl=await ev(FIELDS); co=await ev(OPTS,'c'); so=await ev(OPTS,'s0')
      ok(f"{name} owner: Send to sign asks signers in order and the contract it signs", 's0' in fl and 's5' in fl and any('Employment:' in o and 'Therapist' in o for o in co) and any('(client)' in o for o in so), [fl, co[:3]])
      kw=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.s0.options].find(x=>/Kwesi/.test(x.textContent));return o&&o.value}")
      cl=await ev("()=>{var o=[...document.querySelector('.lz-dlg form').elements.s1.options].find(x=>/client/.test(x.textContent));return o&&o.value}")
      await dialog_submit(pg,{'t':'Handbook 2027','s0':kw,'s1':cl})
      call=await ev(LAST,'sg_send'); ok(f"{name} owner: sending keeps the signing order", call and call[1].get('signers_')==[kw,cl] and call[1].get('title_')=='Handbook 2027' and call[1].get('link_type_') is None, call)
      # Sign app
      await ev(GO,"sign"); await pg.wait_for_timeout(1000)
      await ev(CLICK,'[data-panel="sign"] [data-sg-tab="all"]'); await pg.wait_for_timeout(400); t=await ev(TXT,'sign')
      ok(f"{name} owner: All shows every request with its state", all(x in t for x in ['SG-0004','SG-0001','SG-0002','SG-0003','signed by everyone','not signed','cancelled','waiting for signatures']), t[:500])
      ok(f"{name} owner: Sign tabs and buttons share one sideways line", await ev(ONEROW,'sign')=='ok', await ev(ONEROW,'sign'))
      await pg.screenshot(path=f"{SHOT}/{name}-owner-sign.png", full_page=True)
      async with ctx.expect_page() as pop:
        await ev(ROWBTN,['sign','SG-0001','[data-sg-act="record"]'])
      rec=await pop.value; await rec.wait_for_load_state(); await rec.wait_for_timeout(300); rt=await rec.evaluate("document.body.innerText")
      ok(f"{name} owner: the signed record lists signers, typed names, signatures and the fingerprint", 'Kwesi Staff' in rt and 'Client One' in rt and HANDBOOK in rt and await rec.evaluate("document.querySelectorAll('svg.sg-sig path').length")==2 and 'not a certified electronic signature' in rt, rt[:400])
      await rec.click('#chk-b'); await rec.wait_for_timeout(800)
      ok(f"{name} owner: Check the file is unchanged compares the stored file", 'Unchanged' in await rec.evaluate("document.getElementById('chk').textContent"), await rec.evaluate("document.getElementById('chk').textContent"))
      await rec.screenshot(path=f"{SHOT}/{name}-signed-record.png", full_page=True); await rec.close()
      await ev(ROWBTN,['sign','SG-0004','[data-sg-act="cancel"]']); await dialog_submit(pg,{'r':'Wrong month'})
      call=await ev(LAST,'sg_cancel'); ok(f"{name} owner: cancelling a request needs a reason", call and call[1].get('reason_')=='Wrong month', call)
      ok(f"{name} owner: no page errors or browser pop-ups", not errs, errs[:2]); await ctx.close()
      # ================================================================ staff asked to sign
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN,'staff',[],'staff'); ev=pg.evaluate
      menu=await ev("()=>[...document.querySelectorAll('.ws-b[data-go]')].map(x=>x.dataset.go)")
      ok(f"{name} staff: Documents and Sign are in the staff menu", 'documents' in menu and 'sign' in menu, menu[:12])
      await ev(CLICK,'.ws-b[data-go="documents"]'); await pg.wait_for_timeout(1000); t=await ev(TXT,'documents')
      ok(f"{name} staff: only folders open to him, no figures, no bin, no new folder", 'Policies' in t and 'Spa SOPs' not in t and 'Board' not in t and 'Storage used' not in t and not await ev("!!document.querySelector('[data-panel=\"documents\"] [data-dc-tab=\"bin\"],[data-panel=\"documents\"] [data-dc-act=\"folder\"]')"), t[:300])
      ok(f"{name} staff: he cannot change or bin a file someone else added", not await ev(HAS,['documents','Staff handbook','[data-dc-act="edit"]']) and await ev(HAS,['documents','Staff handbook','[data-dc-act="open"]']))
      await ev(CLICK,'.ws-b[data-go="sign"]'); await pg.wait_for_timeout(1000); t=await ev(TXT,'sign')
      ok(f"{name} staff: To sign shows the leave form waiting for him", 'Leave form for December' in t and 'SG-0004' in t and not await ev("!!document.querySelector('[data-panel=\"sign\"] [data-sg-act=\"new\"]')"), t[:300])
      await ev(ROWBTN,['sign','SG-0004','[data-sg-act="sign"]']); await pg.wait_for_selector('.sg-pad', timeout=4000)
      await sign_flow(pg, ctx, 'staff', name, 'Kwesi Staff')
      await ev(ROWBTN,['sign','SG-0004','[data-sg-act="sign"]']); await pg.wait_for_selector('.sg-pad', timeout=4000)
      await pg.click('[data-sg-decline]'); await dialog_submit(pg,{'r':'The dates are wrong'})
      call=await ev(LAST,'sg_decline'); ok(f"{name} staff: I will not sign asks why and sends it", call and call[1].get('reason_')=='The dates are wrong', call)
      ok(f"{name} staff: no page errors or browser pop-ups", not errs, errs[:2]); await ctx.close()
      # ================================================================ a changed file is caught
      ctx,pg,errs=await page(b,vp,dsf,'admin.html',ADMIN,'staff',[],'staff',bad=True); ev=pg.evaluate
      await ev(CLICK,'.ws-b[data-go="sign"]'); await pg.wait_for_timeout(1000)
      await ev(ROWBTN,['sign','SG-0004','[data-sg-act="sign"]']); await pg.wait_for_selector('.sg-pad', timeout=4000)
      async with ctx.expect_page() as pop:
        await pg.click('[data-sg-open]')
      await (await pop.value).close(); await pg.wait_for_timeout(700)
      fp=await ev("()=>document.querySelector('[data-sg-fp]').textContent")
      ok(f"{name} staff: a file that differs from the one sent is flagged before signing", 'NOT the file that was sent' in fp, fp)
      ok(f"{name} tampered: no page errors", not errs, errs[:2]); await ctx.close()
      # ================================================================ client portal
      ctx,pg,errs=await page(b,vp,dsf,'portal.html',PORTAL,dcrole='client'); ev=pg.evaluate
      t=await ev("()=>{var c=document.getElementById('sg-portal');return c&&!c.hidden?c.innerText:''}")
      ok(f"{name} client: the portal shows Documents to sign with the leave form waiting for her", 'Documents to sign' in t and 'Leave form for December' in t and 'Waiting for your signature' in t and 'Signed by everyone' in t, t[:300])
      await pg.screenshot(path=f"{SHOT}/{name}-client-portal.png", full_page=False)
      await ev(CLICK,'[data-sg-sign]'); await pg.wait_for_selector('.sg-pad', timeout=4000)
      await sign_flow(pg, ctx, 'client', name, 'Client One')
      ok(f"{name} client: no page errors or browser pop-ups", not errs, errs[:2]); await ctx.close()
    await b.close()
  f=[r for r in R if not r[1]]
  for n,c,i in R: print(('PASS ' if c else 'FAIL ')+n+('' if c else '  :: '+str(i)))
  print(f"{len(R)-len(f)} of {len(R)} passed")
asyncio.run(main())
