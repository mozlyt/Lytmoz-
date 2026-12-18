# Wave C release 3 — Apps 27 Manufacturing and 28 Shop Floor (18 Dec 2026)

Owner approved the spec with the recommended choices (18 Dec 2026): materials are Inventory items marked "material" and are not sold; they are counted in small whole units (ml, g, pieces, cm); someone other than the worker confirms the output before it goes into stock.

## 27 Manufacturing (`assets/manufacturing-app.js`, panel `manufacturing`)
- **Materials:** added here (or an unsold Inventory item marked as a material), with a unit, a cost per unit and a low-stock warning. Stock is recorded in Inventory as usual.
- **Recipes:** for each product, what one batch uses and how many it makes, with materials cost per batch and per item. Changing a recipe makes a new current version; planned orders keep their amounts.
- **Production orders `MO-0001…`:** N batches for a worker, with a due date. The worker is notified (link to Shop Floor). Shortages show per material; with Purchase access, "Order what is missing" drafts one purchase order for the missing amounts at cost.
- **Confirm (`production.confirm`, sensitive):** someone other than the person who made it checks the count, then the materials leave the store (Inventory "adjust" moves marked `production`) and the good items enter it at true cost (materials used ÷ good items), which becomes the product's cost. Or send it back with a reason. Confirming is refused while any material is short.
- Needs you: counts to confirm; late orders. Notifications: worker on new order or cancel; confirmers on finish; planner on confirm.

## 28 Shop Floor (panel `shopfloor`, every staff member)
- **My production:** what to make, what each order needs, Start / Pause / Resume / Finish (good and wasted counts), time worked; what waits for the count to be confirmed. Managers also see "The floor" (everything being made).

## Changes to live functions (one line each, from the exact live text)
- `sm_money`: stock bought skips production stock-ins (`source is null`), so Money does not count production as new spending.
- `sm_context`: products carry `kind` and `unit`; the Point of Sale sale and hand-out lists leave materials out.
- `pos_sale_add`: refuses to sell a material.
Grants unchanged.

## Keys
- `production.manage` already existed for App 27 (no grants) and is reused; `production.confirm` is new (sensitive). Workers need no key.
- Names use `mf` (Surveys uses `sf`, Meetings `mt`, Maintenance `mn`).

## Tests
- `tests/db/manufacturing_test.sql` 69/69 (Money still counts only what was bought; true cost GH₵7.89 flows into the sale); 35 other DB suites unchanged.
- `tests/ui/manufacturing_ui.py` 60/60 (owner phone + desktop, manager, confirmer, worker, Point of Sale list); all 14 browser suites pass (one-row 97/97, menu 102/102); contract 272/272.
- Evidence: `docs/evidence/manufacturing/`.

## Live release (18 Dec 2026)
- `20261218161133_app27_28_manufacturing_shopfloor` applied with owner approval. Before `46a6ab66`; after `3af61ff3` = tested copy (668 functions, 187 triggers, rls_off 0, nothing new open to anon). `sm_money`, `sm_context`, `pos_sale_add` keep their callers.
- Live read-only check as the owner: Manufacturing opens (manage + confirm; 2 staff to give orders to), Stock & Money still opens with the Money summary, Needs you works. No materials yet.
