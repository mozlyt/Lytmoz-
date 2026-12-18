# Wave D release 2 — App 49 Data Cleaning and App 50 Data & storage (18 Dec 2026)

Owner approved the D2 plan (18 Dec 2026, "Go ahead").

## 49 Data Cleaning (`assets/data-apps.js`, panel `datacleaning`)
Findings are worked out from the records each time the screen opens; nothing changes by itself.
- **Duplicates:** POS customers with the same name (ignoring spaces and capitals); suppliers sharing a phone (in any written form, e.g. `+233 24…` and `024…`) or an email; products with the same name; CRM leads with the same WhatsApp number; client accounts with the same phone.
- **Gaps:** suppliers with no phone or email; products for sale with no price; products with no cost price (profit can't be worked out).
- **Not a problem:** sets a finding aside, with an optional reason. It stays hidden until another record joins it; "Bring back" undoes it.
- **Merge (after a confirmation that says it cannot be undone):**
  - Customers: their sales move to the customer kept; the other phone and notes are added to its notes; the duplicate is removed. A full copy of each removed customer is kept in History.
  - Suppliers: products and unpaid purchase orders move to the supplier kept, which gains any missing phone or email. The duplicate is **closed, not removed**, because paid purchase orders cannot change (a rule HQ already has); they stay with it, and its notes say where it was merged.
- Products, leads and client accounts are fixed in their own apps; the finding has an "Open …" button. Client accounts are never merged here because that would touch sign-in.
- **Change from the plan:** an "email address looks wrong" check was dropped. The email list already refuses badly formed addresses, so it could never find anything. It was replaced by "client accounts with the same phone".
- Key `data.clean` (App 49, sensitive). Needs you shows "Possible duplicates: N" to the owner and holders of the key. Every merge, set-aside and bring-back is in History, which cannot be changed.

## 50 Data & storage (panel `datastorage`, owner only, read-only)
- Database size against the free plan's 500 MB per project, and files against 1 GB, which is shared by every project in the Supabase organisation. Bars turn orange at 80%.
- Each storage area with its files, total size and per-file limit.
- Exact records per app for 26 main record types.
- The 15 largest tables, with the database's own row estimate.
- The app tile is renamed from "Databases" to "Data & storage".

## Tests
- `tests/db/data_cleaning_storage_test.sql` 47/47 on a private copy of live. Covers who can open each app, every check, the spacing, capitals and phone formats, set-aside and bring-back, refused merges, customer and supplier merges (a paid order stays, a draft order moves), History, Data & storage figures and access. The 39 other DB suites are unchanged.
- `tests/ui/data_cleaning_storage_ui.py` 50/50 (owner on phone and desktop; the warning colour near the limit; staff with and without `data.clean`). Contract tests 272/272; all 19 browser suites pass (menu test updated for 71 working apps, one-row 106/106).
- Evidence: `docs/evidence/data-cleaning-storage/`.

## Live release (18 Dec 2026)
- `20261218221812_app49_50_data_cleaning_storage` applied with owner approval. Before `0c973b0c`; after `2a6fffdb` = tested copy (718 functions, 196 triggers, rls_off 0, nothing new open to anon).
- Live read-only check as the owner: Data Cleaning opens with 1 finding on real data (two client accounts sharing a phone) and no gaps; Needs you shows it. Data & storage: database 32.3 MB of 500 MB; 3 storage areas, all empty; 26 record types counted; largest table `activity_logs`. Documents still opens.
