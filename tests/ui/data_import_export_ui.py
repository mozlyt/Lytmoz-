import asyncio
import os
from pathlib import Path
from playwright.async_api import async_playwright

ROOT = os.path.dirname(os.path.abspath(__file__))
BASE = open(ROOT + "/owner-stub.js").read() + "\n" + open(ROOT + "/data-import-export-stub.js").read()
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
            context = await browser.new_context(viewport=viewport, device_scale_factor=scale, accept_downloads=True)
            page = await context.new_page()
            errors = []
            page.on("pageerror", lambda error: errors.append(str(error)))
            await page.route("**/*.supabase.co/**", lambda route: route.fulfill(body="{}", content_type="application/json"))
            await page.route("**/supabase.js", lambda route, *args: route.fulfill(body=BASE, content_type="application/javascript"))
            await page.goto("http://localhost:8765/admin.html")
            await page.wait_for_timeout(1800)
            await page.evaluate(GO, "owner:data-transfer")
            await page.wait_for_timeout(500)

            body = await page.evaluate(TEXT)
            ok(name + ": Data Import & Export opens in Owner workspace",
               "Data Import & Export" in body and "Import preparation" in body)
            ok(name + ": import policy explicitly prohibits live-table writes",
               "does not write into HQ tables" in body)

            async with page.expect_download() as download_info:
                await page.click("#data-export")
            audit_download = await download_info.value
            audit_csv = Path(await audit_download.path()).read_text(encoding="utf-8-sig")
            ok(name + ": governance audit export preserves quotes and comma as valid CSV",
               "lytmoz-governance-audit-" in audit_download.suggested_filename
               and '"Owner said ""quoted"", and comma"' in audit_csv, audit_csv[:160])

            await page.select_option("#data-export-kind", "activity")
            async with page.expect_download() as download_info:
                await page.click("#data-export")
            activity_download = await download_info.value
            activity_csv = Path(await activity_download.path()).read_text(encoding="utf-8-sig")
            serialized_details = '{"note":"line, quote \\"x\\""}'
            escaped_details = '"' + serialized_details.replace('"', '""') + '"'
            ok(name + ": activity log export serializes object values safely",
               "lytmoz-activity-log-" in activity_download.suggested_filename
               and escaped_details in activity_csv, activity_csv[:160])

            valid_csv = b'name,notes\nAma,"said ""yes"", fine"\nKofi,"two\nlines"\n'
            await page.locator("#data-import-file").set_input_files({
                "name": "sample.csv", "mimeType": "text/csv", "buffer": valid_csv
            })
            await page.wait_for_function("() => (document.getElementById('owner-view')||{}).innerText.includes('2 data rows')")
            preview = await page.evaluate(TEXT)
            ok(name + ": quoted commas, escaped quotes and multiline fields preview correctly",
               'said "yes", fine' in preview and "two lines" in preview)
            async with page.expect_download() as download_info:
                await page.click("#data-clean-download")
            clean_download = await download_info.value
            clean_csv = Path(await clean_download.path()).read_text(encoding="utf-8-sig")
            ok(name + ": validated CSV can be downloaded without server upload",
               "lytmoz-validated-import-" in clean_download.suggested_filename
               and 'said ""yes"", fine' in clean_csv and "two\nlines" in clean_csv)

            await page.locator("#data-import-file").set_input_files({
                "name": "bad-width.csv", "mimeType": "text/csv", "buffer": b"name,notes\nAma\n"
            })
            await page.wait_for_function("() => (document.getElementById('owner-view')||{}).innerText.includes('expected 2')")
            ok(name + ": malformed row width is reported and clean download is disabled",
               await page.locator("#data-clean-download").is_disabled())

            await page.locator("#data-import-file").set_input_files({
                "name": "unclosed.csv", "mimeType": "text/csv", "buffer": b'name,notes\nAma,"unfinished'
            })
            await page.wait_for_function("() => (document.getElementById('owner-view')||{}).innerText.includes('unclosed quoted field')")
            ok(name + ": unclosed quoted field produces a visible error",
               "unclosed quoted field" in await page.evaluate(TEXT))
            ok(name + ": layout fits viewport and import performs no writes",
               await page.evaluate("document.documentElement.scrollWidth <= window.innerWidth + 1")
               and await page.evaluate("window.__TRANSFER_WRITES.length === 0"))
            ok(name + ": no uncaught browser errors", not errors, errors[:2])
            await context.close()
        await browser.close()


try:
    asyncio.run(main())
finally:
    for name, condition, detail in RESULTS:
        print(("PASS" if condition else "FAIL"), name, "|", str(detail)[:120])
    print("%d of %d passed" % (sum(1 for result in RESULTS if result[1]), len(RESULTS)))
