# Navigation: refresh reopens the same screen; Back returns to the same place (18 Dec 2026)

Owner request (18 Dec 2026): "When refreshing let it be on the [app] you open and when you go back it should go back to where you were, not to the top." Plan sent and approved ("Go ahead").

## What changed (`admin.html` only; no database change; sign-in, sign-out and password recovery untouched)
- **Each step remembers its place.** Every screen was already one step in the phone's back history. The step now also keeps how far down you had scrolled. It is saved as you scroll (after 150 ms) and again at the moment you tap anything, so a quick tap still saves it. The browser's own scroll jump is switched off (`history.scrollRestoration = 'manual'`) so it does not fight HQ.
- **Back and Forward return to the same place.** After the screen reopens, HQ waits for its list to load (up to 3 s), scrolls to the saved place and holds it for half a second while the app finishes drawing. If you scroll by hand meanwhile, it stops at once. Opening a new screen still starts at the top.
- **A refresh reopens the same screen.** After sign-in, `showApp` reopens the saved step (from the tab's history, or a copy in this tab's session storage) instead of Home or My Workspace, at the same place. It is ignored when it belongs to someone else (each step carries the user id), when the screen cannot open, or when it was saved by an older HQ version; then Home / My Workspace opens as before.
- **Staff apps.** Back for staff now reopens apps opened from My Workspace (Maintenance, Shop Floor, Purchase, …). Before, it fell back to My Workspace.

## Tests
- `tests/ui/nav_resume_ui.py` 18/18 on the new version; on the old version 13/18 (Back went to the top, refresh opened Home, staff Back dropped to My Workspace).
- Covers: new screens open at the top; Back and Forward to the same place; a tap straight after scrolling; refresh for owner and staff; Back after a refresh; hand scrolling is never fought; another person's saved screen is ignored.
- The test blocks HQ's service worker, because the offline cache would serve the real sign-in library on refresh instead of the test's stand-in.
- All 15 regression browser suites pass; the 17 older suites give identical results on the old and new version (known pre-existing failures: stale dates in appointments 2, approvals 6, helpdesk 2, projects 2; Service Contracts stays on "Loading" in wave2 2); contract 272/272.
