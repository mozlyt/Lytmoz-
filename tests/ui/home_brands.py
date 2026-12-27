"""Home page browser check (27 Dec 2026): brands slide into one row; menu has All services.

Serves nothing itself: expects the repository on http://127.0.0.1:8765/.
Saves phone and laptop pictures to tests/ui/out/home-brands/.
"""
import json, os, sys
from playwright.sync_api import sync_playwright

BASE = os.environ.get('LZ_BASE', 'http://127.0.0.1:8765/')
OUT = os.path.join(os.path.dirname(__file__), 'out', 'home-brands')
os.makedirs(OUT, exist_ok=True)
fails = []

def check(ok, msg):
    print(('PASS ' if ok else 'FAIL ') + msg)
    if not ok: fails.append(msg)

with sync_playwright() as pw:
    b = pw.chromium.launch()
    for w, h, tag, mobile in [(412, 915, 'phone', True), (360, 780, 'small-phone', True), (1280, 900, 'laptop', False)]:
        ctx = b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=2 if mobile else 1, is_mobile=mobile, has_touch=mobile)
        p = ctx.new_page()
        errs = []
        p.on('pageerror', lambda e: errs.append(str(e)))
        p.route('**/*', lambda r: r.abort() if not r.request.url.startswith(BASE) and 'fonts.g' not in r.request.url else r.continue_())
        p.goto(BASE, wait_until='domcontentloaded')
        p.wait_for_timeout(700)
        hidden = p.eval_on_selector_all('.lz-brand', 'els => els.map(e => +getComputedStyle(e).opacity)')
        check(all(o < 0.05 for o in hidden), f'{tag}: brands wait off-screen before the row is seen')
        p.evaluate("() => { const s = document.querySelector('#clients'); scrollTo({ top: s.getBoundingClientRect().top + scrollY - 40, behavior: 'instant' }); }")
        p.wait_for_timeout(330)
        p.screenshot(path=f'{OUT}/{tag}-1-sliding-in.png')
        p.wait_for_timeout(1700)
        p.screenshot(path=f'{OUT}/{tag}-2-in-line.png')
        info = p.evaluate("""() => { const r = document.querySelector('.lz-brands'); const tops = [...r.children].map(li => Math.round(li.getBoundingClientRect().top));
          return { tops, sw: r.scrollWidth, cw: r.clientWidth, docw: document.documentElement.scrollWidth, vw: innerWidth,
                   op: [...r.children].map(li => +getComputedStyle(li).opacity) }; }""")
        print(tag, json.dumps(info))
        check(len(set(info['tops'])) == 1, f'{tag}: all brands sit in one line')
        check(all(o > 0.99 for o in info['op']), f'{tag}: all brands visible after sliding in')
        check(info['docw'] <= info['vw'], f'{tag}: page does not scroll sideways')
        check(info['sw'] <= info['cw'] + 1, f'{tag}: the three brands fit without swiping')
        logo = p.eval_on_selector('.lz-brand img[alt="MOZLYT logo"]', 'i => i.complete && i.naturalWidth')
        check(bool(logo), f'{tag}: MOZLYT logo picture loads')
        shown = p.eval_on_selector_all('.lz-brand-name, .lz-brand-place', 'els => els.filter(e => e.getBoundingClientRect().width > 2).length')
        check(shown == 0, f'{tag}: names and places under the logos are hidden')
        href = p.eval_on_selector('.lz-brand img[alt="MOZLYT logo"]', 'i => i.closest("a").getAttribute("href")')
        check(href == 'https://mozlyt.com', f'{tag}: tapping the MOZLYT logo opens mozlyt.com')
        p.evaluate("() => scrollTo({ top: 0, behavior: 'instant' })")
        p.wait_for_timeout(200)
        p.click('#lz-menu-btn')
        p.wait_for_timeout(300)
        p.screenshot(path=f'{OUT}/{tag}-3-menu.png')
        btn = p.locator('#lz-menu a.lz-menu-all')
        check(btn.is_visible() and btn.get_attribute('href') == '/services/', f'{tag}: menu shows All services, going to /services/')
        check(not errs, f'{tag}: no page errors {errs}')
        ctx.close()
    ctx = b.new_context(viewport={'width': 412, 'height': 915}, reduced_motion='reduce')
    p = ctx.new_page()
    p.route('**/*', lambda r: r.abort() if not r.request.url.startswith(BASE) else r.continue_())
    p.goto(BASE, wait_until='domcontentloaded'); p.wait_for_timeout(500)
    op = p.eval_on_selector_all('.lz-brand', 'els => els.map(e => +getComputedStyle(e).opacity)')
    check(all(o > 0.99 for o in op), 'reduced motion: brands shown still, no sliding')
    b.close()

sys.exit(1 if fails else 0)
