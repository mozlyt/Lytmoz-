# Wave C release 4 — App 33 Kitchen Display (18 Dec 2026)

Owner approved the spec (18 Dec 2026): a simple order screen linked to Point of Sale. Wave C is complete with this release.

## 33 Kitchen Display (`assets/kitchen-app.js`, panel `kitchen`)
- **Counter (`pos.sell`):** "+ Kitchen order" with a name or table, up to 8 Point of Sale products (materials are not offered) and a note. Open orders show their state, items, total and how long they have waited; Paid (cash or MoMo), Collected, Cancel (own orders; a sales manager can cancel any unpaid order; a reason is required).
- **Paid** records one Point of Sale sale per item through the existing `pos_sale_add`, at the price when the order was taken, so stock, seller holdings and Money follow the usual rules: a seller sells from the stock they hold, a manager or the owner sells from the store. All items are recorded together or none (a seller not holding one item gets the Point of Sale message and nothing is recorded). The sale note names the order (`K-0001 · Table 3`). A paid order cannot be cancelled or have its payment changed.
- **Kitchen screen (`kitchen.work`, also sales managers and the owner):** big cards in New / Preparing / Ready (three columns on a wide screen, stacked on a phone), with waiting minutes coloured green, amber and red (10 and 20 minutes by default), items and the note. One tap moves an order on; "Back a step" undoes a tap. Kitchen-only staff never see prices or money.
- **Refreshes itself** every 5 seconds while open (not while a form is open, and not when the screen is hidden), and **beeps once** for each new order (Web Audio, no sound file; the beep is a setting).
- **Ready** notifies the person who took the order. Needs you: "Ready: …" for them; "Collected but not paid" for sales managers.
- **Settings and day summary** (owner and sales managers): amber/red minutes, beep on/off; orders today, average wait until ready, paid today, not paid.
- Not included: taking ingredients out of stock with Manufacturing recipes (can be added later).

## Keys
- New `kitchen.work` (App 33). Taking orders and payments use the existing `pos.sell`; the manager view uses `pos.manage`.
- Names use `kd` (unused before).

## Tests
- `tests/db/kitchen_display_test.sql` 54/54 (payment all-or-nothing; seller vs store sale; prices hidden from kitchen staff); 36 other DB suites unchanged.
- `tests/ui/kitchen_ui.py` 51/51 (owner phone + desktop, kitchen staff, seller; refresh and beep; three columns on desktop); all 16 browser suites pass (one-row 100/100, menu 104/104); contract 272/272.
- Evidence: `docs/evidence/kitchen/`.

## Live release (18 Dec 2026)
- `20261218174015_app33_kitchen_display` applied with owner approval. Before `3af61ff3`; after `93b3f278` = tested copy (678 functions, 189 triggers, rls_off 0, nothing new open to anon).
- Live read-only check as the owner: Kitchen Display opens (take + work + manager; settings 10/20 minutes, beep on; no products yet), Point of Sale still opens, Needs you works.
