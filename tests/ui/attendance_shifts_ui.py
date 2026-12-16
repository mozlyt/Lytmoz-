# App 55 desktop and mobile acceptance checks; all attendance calls use a local stub.
import asyncio
import os
from playwright.async_api import async_playwright
from lz_auto import auto_js, native

ROOT = os.path.dirname(os.path.abspath(__file__))
BASE = open(ROOT + "/owner-stub.js").read() + "\n" + open(ROOT + "/attendance-shifts-stub.js").read()
RESULTS = []


def check(name, condition, detail=""):
    RESULTS.append((name, bool(condition), detail))


async def main():
    async with async_playwright() as p:
        browser = await p.chromium.launch(args=["--no-sandbox"])
        for name, viewport, scale in (
            ("phone", {"width": 412, "height": 915}, 2),
            ("desktop", {"width": 1366, "height": 900}, 1),
        ):
            context = await browser.new_context(viewport=viewport, device_scale_factor=scale)
            page = await context.new_page()
            errors = []
            page.on("pageerror", lambda error: errors.append(str(error)))
            page.on("dialog", native(errors))
            await page.add_init_script(auto_js("Attendance acceptance test"))
            await page.route("**/*.supabase.co/**", lambda route: route.fulfill(body="{}", content_type="application/json"))
            await page.route("**/supabase.js", lambda route: route.fulfill(body=BASE, content_type="application/javascript"))
            await page.goto("http://localhost:8765/admin.html")
            await page.wait_for_timeout(1200)
            await page.evaluate("""() => {
              const button = document.createElement('button');
              button.dataset.go = 'attendance';
              button.hidden = true;
              document.body.appendChild(button);
              button.click();
              button.remove();
            }""")
            await page.wait_for_timeout(250)
            text = await page.locator("#att-root").inner_text()
            heading = await page.locator('[data-panel="attendance"] h2').inner_text()
            check(name + ": page loads check-in controls", heading == "Attendance & Shifts" and "Check in" in text)
            await page.locator("[data-att-punch='in']").click()
            await page.wait_for_timeout(150)
            check(name + ": check-in records and enables check-out",
                  "Checked in:" in await page.locator("#att-root").inner_text()
                  and await page.locator("[data-att-punch='out']").is_enabled()
                  and await page.evaluate("window.__ATTENDANCE_RPC.some(([name,args]) => name === 'attendance_punch' && args.kind_ === 'in')"))
            await page.locator("[data-att-punch='out']").click()
            await page.wait_for_timeout(150)
            check(name + ": check-out is recorded",
                  "Checked out:" in await page.locator("#att-root").inner_text()
                  and await page.evaluate("window.__ATTENDANCE_RPC.some(([name,args]) => name === 'attendance_punch' && args.kind_ === 'out')"))
            await page.locator("[data-att-tab='team']").click()
            check(name + ": manager can open team attendance", "Team register" in await page.locator("#att-root").inner_text())
            await page.locator("[data-att-tab='shifts']").click()
            await page.locator("[data-att-new-shift]").click()
            check(name + ": manager can open shift editor",
                  await page.locator("#att-shift-form").count() == 1
                  and "Add shift schedule" in await page.locator("#att-root").inner_text())
            check(name + ": layout fits viewport",
                  await page.evaluate("document.documentElement.scrollWidth <= window.innerWidth + 1"))
            check(name + ": no uncaught browser errors", not errors, "; ".join(errors[:2]))
            await context.close()
        await browser.close()


try:
    asyncio.run(main())
finally:
    for name, passed, detail in RESULTS:
        print("PASS" if passed else "FAIL", name, "|", detail)
    print("%d of %d passed" % (sum(1 for _, passed, _ in RESULTS if passed), len(RESULTS)))
