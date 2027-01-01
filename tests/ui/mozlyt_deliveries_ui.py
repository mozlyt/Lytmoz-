# Phone pictures and checks of MOZLYT deliveries in Shipping & Delivery (1 Jan 2027), with stand-in data (no network,
# nothing saved anywhere). Serve the repo on :8765 first. Pictures go to tests/ui/out/mozlyt-deliveries/.
import asyncio, os, sys
from playwright.async_api import async_playwright
ROOT=os.path.dirname(os.path.abspath(__file__))
OWNER=open(ROOT+'/owner-stub.js').read(); WORK=open(ROOT+'/work-stub.js').read()
# the Shipping app's own delivery jobs: none yet, as in the live HQ
SD="""(function(){var oc=window.supabase.createClient;window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c);
 c.rpc=function(n,a){if(n==='sd_context')return Promise.resolve({data:{can_manage:true,jobs:[],events:[],team:[]},error:null});return or(n,a)};return c}})();"""
SHOTS=os.path.join(ROOT,'out','mozlyt-deliveries'); os.makedirs(SHOTS,exist_ok=True)
R=[]
def ok(n,c,i=''): R.append((n,bool(c),i))
GO="(k)=>{var b=document.createElement('button');b.dataset.go=k;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TXT="(id)=>(document.getElementById(id)||{}).innerText||''"
BR="(a)=>__BRIDGE.filter(b=>b.action===a)"
async def page(b,vp,dsf,pre="",body=""):
  ctx=await b.new_context(viewport=vp,device_scale_factor=dsf,is_mobile=vp['width']<500,has_touch=vp['width']<500); pg=await ctx.new_page(); errs=[]
  pg.on("pageerror", lambda e: errs.append(str(e)))
  await pg.route("**/*.supabase.co/**", lambda r: r.fulfill(body="{}", content_type="application/json"))
  await pg.route("**/supabase.js", lambda r, *a: r.fulfill(body=pre+body, content_type="application/javascript"))
  await pg.goto("http://localhost:8765/admin.html"); await pg.wait_for_timeout(2500); return ctx,pg,errs
async def wait(pg,ms=800): await pg.wait_for_timeout(ms)
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(args=["--no-sandbox"])
    for name,vp,dsf in (("phone",{"width":412,"height":915},2),("laptop",{"width":1366,"height":900},1)):
      ctx,pg,errs=await page(b,vp,dsf,body=OWNER+"\n"+WORK+"\n"+SD); ev=pg.evaluate; who=name+" owner: "
      await ev(GO,"shippingdelivery"); await wait(pg,1500); t=await ev(TXT,"sd-cw")
      ok(who+"Shipping & Delivery shows MOZLYT deliveries that need a person", 'Abena Ofori' in t and 'Kofi Asante' in t, t[:300])
      ok(who+"a delivery that is going fine is not in the open list", 'Yaw Boateng' not in t)
      ok(who+"MOZLYT was asked for its deliveries through the bridge", any(x['part']=='deliveries' for x in await ev(BR,'list')))
      ok(who+"the Shipping app's own jobs still show below", 'Create delivery job' in await ev(TXT,"sd-root") or 'delivery' in (await ev(TXT,"sd-root")).lower())
      await pg.screenshot(path=f"{SHOTS}/1-{name}-shipping-mozlyt-deliveries.png", full_page=False)
      await pg.click("[data-cw-open] >> text=Abena Ofori"); await wait(pg); t=await ev(TXT,"sd-cw")
      ok(who+"opening a delivery shows what it needs and riders to send it to", 'No rider yet' in t and 'Kwame Mensah' in t and 'Send to a rider' in t and 'Problem handled' in t, t[:400])
      await pg.screenshot(path=f"{SHOTS}/2-{name}-delivery-no-rider.png", full_page=True)
      f="[data-cw-action='0']"
      await pg.fill(f+" [name=p_phone]","555"); await pg.click(f+" button[type=submit]"); await wait(pg)
      ok(who+"a short number is refused on the form", "Write the rider's phone number" in await ev(TXT,"sd-cw"))
      await pg.fill(f+" [name=p_phone]","024 555 1111"); await pg.click(f+" button[type=submit]"); await wait(pg,1200)
      c=(await ev(BR,'send'))[-1]; t=await ev(TXT,"sd-cw")
      ok(who+"sending goes to MOZLYT with the delivery and the phone only", c['business']=='mozlyt' and c['item']=='61' and c['args']=={'p_phone':'024 555 1111'}, str(c))
      ok(who+"the result shows on the card", 'Send to a rider: done in MOZLYT' in t or 'sent it to Kwame' in t, t[:500])
      await pg.screenshot(path=f"{SHOTS}/3-{name}-sent-to-rider.png", full_page=True)
      await pg.click("[data-cw-back]"); await wait(pg)
      await pg.click("[data-cw-view='team']"); await wait(pg)
      await pg.click("[data-cw-open] >> text=Kofi Asante"); await wait(pg); t=await ev(TXT,"sd-cw")
      ok(who+"a rider's problem is shown first", 'Rider reported a problem: Customer not answering' in t)
      await pg.screenshot(path=f"{SHOTS}/4-{name}-rider-problem.png", full_page=True)
      f="[data-cw-action='1']"
      await pg.fill(f+" [name=p_note]","Called Kofi, he is at the gate now"); await pg.click(f+" button[type=submit]"); await wait(pg,1200)
      c=(await ev(BR,'handled'))[-1]; t=await ev(TXT,"sd-cw")
      ok(who+"Problem handled goes to MOZLYT with the note", c['item']=='62' and c['args']=={'p_note':'Called Kofi, he is at the gate now'}, str(c))
      ok(who+"and the note shows", 'Called Kofi, he is at the gate now' in t, t[:500])
      await pg.screenshot(path=f"{SHOTS}/5-{name}-problem-handled.png", full_page=True)
      ok(who+"the page fits the screen width", await ev("document.documentElement.scrollWidth<=window.innerWidth+1"), await ev("document.documentElement.scrollWidth"))
      ok(who+"no page errors", not errs, "; ".join(errs[:3]))
      await ctx.close()
    await b.close()
  for n,c,i in R: print(("PASS " if c else "FAIL ")+n+("" if c else "  -> "+str(i)[:300]))
  f=sum(1 for x in R if not x[1]); print(f"{len(R)-f} passed, {f} failed"); sys.exit(1 if f else 0)
asyncio.run(main())
