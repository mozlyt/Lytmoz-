# Wave C release 1 — Apps 29 Purchase and 30 Barcode (18 Dec 2026)

Owner approved the Wave C spec (18 Dec 2026): owner approval above GH₵5,000; order Purchase + Barcode first.

## 29 Purchase (`assets/purchase-app.js`, panel `purchase`)
- Suppliers (name unique, phone, email, pay-to, what they supply) and purchase orders `PO-0001…`: draft → waiting for approval → approved → received → paid, or cancelled (reason required; only before anything is received).
- Lines are stock products or other costs (transport, services). Whole quantities only.
- Approval: someone other than the buyer, holding `purchase.approve` (sensitive). Orders above the owner's limit (default GH₵5,000, owner-only setting) wait for the owner. Approvers are notified; "Send back" needs a reason.
- Receiving (part or full) adds Inventory stock-in moves at the order's cost and updates the product cost; the order becomes received when every line has arrived.
- HQ never sends money. After paying the supplier, the buyer marks the order paid with the payment reference. Only lines that are not stock become an approved business expense (category Purchases): Money already counts stock bought when it comes in, so nothing is counted twice. A paid order cannot change.
- Purchase lists low stock with what is on order and the usual supplier (Inventory already puts low stock in Needs you, so Purchase does not repeat it). Needs you: approve, late delivery.
- Keys `purchase.manage`, `purchase.approve` (sensitive). Viewing also allowed with `inventory.manage`. History table is immutable.

## 30 Barcode (`assets/barcode-app.js`, panel `barcode`)
- Scan with the phone camera (browser BarcodeDetector, Chrome on Android) or type a barcode / product code.
- The result opens the existing Point of Sale and Inventory steps (sell, stock in, count) for that product, with their own permissions: no new stock or sales logic.
- Sellers see the price and their own stock only (no cost, no store totals) and have no Labels tab.
- Set or change a product's maker barcode (unique; letters, digits, dots, dashes, underscores; `inventory.manage` or `purchase.manage`). An unknown scanned code can be given to a product.
- Labels: choose counts per product and print a sheet (Code 128 of the barcode, or the product code) through the phone's print / save-as-PDF.
- New columns: `inv_products.barcode`, `inv_products.supplier_id` (additive).

## Tests
- `tests/db/purchase_barcode_test.sql` 53/53; every other DB suite (32) unchanged on the new copy.
- `tests/ui/purchase_barcode_ui.py` 68/68 (owner phone + desktop, buyer, approver, seller); one-row 89/89; menu 96/96; stock & money 68/68; contract 272/272.
- Evidence: `docs/evidence/purchase-barcode/`.

## Live release (18 Dec 2026)
- `20261218124221_app29_30_purchase_barcode` applied with owner approval. Before `4c1c5bbd`; after `89f9c06f` = tested copy (645 functions, rls_off 0, nothing new open to anon).
- Live read-only check as the owner: Purchase opens (manage + approve, limit GH₵5,000, no suppliers or orders yet), Barcode opens (labels allowed; no products yet), an unknown code says not found, Needs you works.
