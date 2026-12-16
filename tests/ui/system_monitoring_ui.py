import asyncio
import os
from playwright.async_api import async_playwright

ROOT = os.path.dirname(os.path.abspath(__file__))
BASE = open(ROOT + "/owner-stub.js").read() + "\n" + open(ROOT + "/system-monitoring-stub.js").read()
RESULTS = []


def ok(name, condition, detail=""):
    RESULTS.append((name, bool(condition), detail))


GO = "(key)=>{var b=document.createElement('button');b.dataset.go=key;b.hidden=true;document.body.appendChild(b);b.click();b.remove();}"
TEXT = "()=>(document.getElementById('owner-view')||{}).innerText||''"


async def main():
    async with async_playwright() as playwright:
        browser = await playwright.chromium.launch(args=["--no-sandbox"])
        for name, viewport, scale in (
            ("phone", {"width": 412, "height": 915}, 2),
            ("desktop", {"width": 1366, "height": 900}, 1),
        ):
            context = await browser.new_context(viewport=viewport, device_scale_factor=scale)
            page = await context.new_page()
            errors = []
            page.on("pageerror", lambda error: errors.append(str(error)))
            await page.add_init_script("window.__MONITOR_FAILURE = '';")
            await page.route("**/*.supabase.co/**", lambda route: route.fulfill(body="{}", content_type="application/json"))
            await page.route("**/supabase.js", lambda route, *args: route.fulfill(body=BASE, content_type="application/javascript"))
            await page.goto("http://localhost:8765/admin.html")
            await page.wait_for_timeout(1800)
            await page.evaluate(GO, "owner:monitor")
            await page.wait_for_timeout(700)

            body = await page.evaluate(TEXT)
            ok(name + ": Owner System Monitoring page opens", "System Monitoring" in body)
            ok(name + ": all four live checks and owner health metrics render",
               "4 / 4" in body and "Owner health snapshot" in body and '"staff":5' in body and '"active":3' in body,
               body[:180].replace("\n", " | "))
            ok(name + ": the page states browser checks are not independent uptime monitoring",
               "not independent external uptime monitoring" in body)

            before = await page.evaluate("window.__MONITOR_RPC")
            await page.click("#monitor-refresh")
            await page.wait_for_function("window.__MONITOR_RPC > " + str(before))
            await page.wait_for_timeout(250)
            ok(name + ": Refresh runs the owner health RPC again",
               await page.evaluate("window.__MONITOR_RPC > " + str(before)))

            await page.evaluate("window.__MONITOR_FAILURE = 'profiles'")
            await page.click("#monitor-refresh")
            await page.wait_for_function("() => (document.getElementById('owner-view')||{}).innerText.includes('Simulated database denial')")
            body = await page.evaluate(TEXT)
            ok(name + ": failed database probe is shown as unavailable with the cause",
               "Unavailable" in body and "Simulated database denial" in body, body[:180].replace("\n", " | "))
            ok(name + ": layout fits the selected viewport",
               await page.evaluate("document.documentElement.scrollWidth <= window.innerWidth + 1"))
            ok(name + ": no uncaught browser errors", not errors, errors[:2])
            await context.close()
        await browser.close()


try:
    asyncio.run(main())
finally:
    for name, condition, detail in RESULTS:
        print(("PASS" if condition else "FAIL"), name, "|", str(detail)[:120])
    print("%d of %d passed" % (sum(1 for result in RESULTS if result[1]), len(RESULTS)))
