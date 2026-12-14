# App 67 source-contract audit

Read-only audit performed against the HQ project and the separate mózlyt business project. This document records what exists today; it does not authorise or apply schema changes.

## Ownership and boundaries

- HQ project: `rfcyjjtujrgzneokjfmd`. Its public schema contains Planning, Appointments, Calendar, invoices/payments and the business-connection registry. It does not currently contain first-class product catalogue, stock ledger, purchasing ledger, or sales ledger tables.
- mózlyt business project: `ziaoopnwhmmrtnmeotia`. This is a separate project and must not be treated as the HQ database. It owns the mózlyt catalogue, seller offers, orders, franchise stock-order requests and related business operations.
- App 67 must be business-scoped. A connected business can supply a projection, but App 67 must not copy source records into new shadow tables or assume every connected business uses mózlyt's schema.

## Verified mózlyt source records

| Concern | Existing source | What it supports | What it does not prove |
|---|---|---|---|
| Catalogue | `products` | Product identity, category, description, media, optional wholesale/suggested price fields | `products.wholesale_price` is null on all 675 current product rows; suggested price is present on only 2 |
| Wholesale price | `product_wholesale` | Product-keyed wholesale prices; 89 rows currently have a price | Coverage is only 89 products; it is not a universal cost feed for the 675-product catalogue, and its freshness/landed-cost meaning needs a business rule |
| Seller offer price | `seller_products` | Seller-specific selling price and active flag | This is a sale price, not a verified unit cost |
| Supplier research | `product_drafts` | Supplier price, supplier currency, shipping/other cost, draft wholesale/suggested prices | Draft/research rows are not necessarily approved live product costs |
| Customer sales | `orders` | Order status, paid flag, total, timestamps and line items stored as JSON | No separate normalised sales-line table or audited cost-of-goods snapshot was identified in this schema |
| Franchise stock supply | `franchise_product_orders`, `franchise_product_order_items` | Requested quantities, unit prices, amount and pending/confirmed/rejected supply-order lifecycle | A supply order is not a stock-on-hand ledger; confirmed order quantity cannot safely be treated as available inventory |
| Selected catalogue items | `franchise_selected_products` | Franchise-to-product selection and a quantity field | The meaning of `qty` as current sellable stock versus selection/planning quantity is not established |
| Cash ledger | `admin_ledger()`, `seller_ledger()`, `franchise_ledger()` | Subscription receipts, stock-order payments, customer payments and seller/franchise/platform payout splits | These are cash movements/payouts, not a full accrual P&L, operating-expense ledger, or gross-margin ledger |
| Service delivery | `bookings` | Service, date, status, amount/price and provider/franchise shares | Does not provide a complete labour-cost, direct-expense or overhead allocation ledger |

## Existing Lytmoz bridge contract

The mózlyt database already contains an HQ bridge guarded by `lytmoz_link` and `lytmoz_open(p_key)`.

Read-only bridge functions verified:
- `lytmoz_summary(p_key)`: operational counts only.
- `lytmoz_orders(p_key, p_status)`: order rows, including customer contact/address fields; this is too broad for App 67 and must not be called just to calculate a forecast.
- `lytmoz_stock_orders(p_key, p_status)`: stock-order summary (reference, amount, state, franchise, line count and pieces), not item-level stock-on-hand.
- `lytmoz_order_row` includes customer-identifying fields. App 67 should receive a dedicated aggregate projection that omits those fields.

Mutation functions exist for order-state and stock-order decisions. App 67 must not call them. Forecasting is read-only; any approved task, purchase request, or price change must be handed off to its owning app and require that app's normal authorisation.

## App 67 integration gates

1. **Business identity and connection:** use the HQ connected-business mapping and the existing per-business bridge. Do not put the mózlyt key or credentials in browser code, logs, or a client-side query.
2. **Product cost:** require a business-approved, effective-dated unit-cost definition. It must state whether the amount includes supplier price, shipping, duties, local transport and other landed costs. Until then, show missing/unverified cost and withhold product quantity and margin recommendations.
3. **Sales:** add a narrowly scoped, read-only sales aggregate/projection returning business-scoped product IDs, quantities, gross sales, currency, sale date and status; exclude customer PII. Define whether refunds, cancellations, unpaid orders and discounts are included.
4. **Inventory:** do not use `franchise_selected_products.qty` or confirmed supply orders as on-hand stock until their semantics are confirmed. Require a stock ledger or an owner-approved stock snapshot with timestamp and location.
5. **Purchasing:** treat pending/confirmed stock orders as commitments or inbound supply according to their actual state; do not auto-create or confirm an order from a forecast.
6. **Finance:** current ledgers describe cash receipts and payout splits, not all operating expenses. App 67 must distinguish cash movement, revenue, contribution and net profit. Expenses entered manually must remain clearly labelled estimates until an authoritative Finance expense feed is available.
7. **Planning:** proposals can be routed to Planning as draft workload only after explicit user approval. App 67 does not own staff availability or appointments.

## Current implementation decision

The present App 67 branch remains a safe foundation:
- Owner-entered monthly expense assumptions and target profit are explicitly labelled.
- Service cost estimates are local calculations, not saved accounting entries or published quotes.
- Product-level sales quantities, purchase capital and price recommendations remain gated.
- No production schema changes, purchasing actions, price writes, staff assignments or deployment are part of this audit.

## Next engineering increment

Build and test a business-scoped, PII-free read-only projection contract for App 67 after the mózlyt source semantics are confirmed. In parallel, establish the authoritative landed-cost and stock-on-hand rules. Only then connect product-level calculations. Keep each connected business's source contract separate and versioned.


## App 67 reporting contract increment

A versioned, read-only projection validator now lives at `assets/app67-sales-projection.mjs`, with tests at `tests/app67-sales-projection.test.mjs`.

The contract requires:
- an explicit business ID and requested date range, checked by the consumer;
- ISO currency and UTC generation / source timestamps;
- a declared, versioned order-state inclusion policy;
- aggregate product rows only, with integer minor-unit money fields;
- reconciled net sales (gross less discounts and refunds);
- an explicit guarantee that customer data is excluded;
- strict field allowlists, so customer names, contacts, addresses, order IDs or other unapproved fields are rejected rather than forwarded.

This is a contract validator and test fixture, not a live bridge or a security boundary by itself. The server-side bridge must enforce business authorisation, aggregate at source, apply the approved order/refund/discount policy, and return only this allowlisted shape. No customer-level order RPC is called by App 67. No production schema, bridge function, credential or data has been changed.

The policy values in tests are illustrative and must be confirmed by the business before production reporting is enabled. The validator does not infer actual revenue treatment, landed unit cost, stock-on-hand or profit.


## App 67 sales-quantity bridge increment

The existing HQ `biz-bridge` already supplies the required security path: it checks the signed-in worker's `bz_ticket` permission for the selected business part, retrieves the business door secret from Vault server-side, and forwards only arguments described in `business_parts`. The source secret is not exposed to the browser. App 67 should reuse this path.

### Source data checks

A read-only schema and aggregate check on the mózlyt source found:
- `orders.items` is a JSON array; the observed line-item shape uses `product_id`, `qty` and `price`.
- The current order table has no currency, discount or refund columns.
- The observed order population contains one cancelled, unpaid order and no paid orders.
- Therefore there is no live paid sales sample with which to validate a financial projection. Do not infer that revenue, discounts, refunds or net sales are zero.

### Draft quantity-only endpoint

Draft SQL is stored in:
- `supabase/bridges/mozlyt/app67-sales-quantities.sql` — source-side read-only `lytmoz_sales_quantities(p_key, p_from, p_to)`.
- `supabase/bridges/hq/app67-mozlyt-sales-action.sql` — adds an `aggregate` action to the existing `mozlyt/orders` business-part descriptor, so the existing `biz-bridge` permission check is reused.
- `assets/app67-sales-quantity-projection.mjs` and `tests/app67-sales-quantity-projection.test.mjs` — strict consumer validation and tests.

The endpoint aggregates product quantities only for orders where `paid = true` and status is `paid` or `delivered`, within an inclusive date period capped at 366 days. It fails closed on malformed included line items and returns no order IDs, customer fields, names, contacts, addresses, notes, payment references, line prices or order totals. The policy is explicit in the response.

### Deliberate blockers

- The SQL files are reviewable integration drafts, not generated Supabase migration files and have not been applied to either live project.
- The HQ business-part action has not been added to the live registry.
- The current source contains no paid orders, so the live endpoint cannot yet be exercised against a real paid sales case.
- Revenue remains disabled until business currency, discounts, refunds, delivery-fee treatment and order inclusion rules are established from authoritative source records.
- Product cost and stock-on-hand remain separate gates. Quantity sold is not inventory available and is not profit.

No production database, Vault secret, bridge deployment, business registry, sales record or order was changed.


### Verification update

The source RPC definition was compiled against the live MOZLYT schema inside a transaction that was explicitly rolled back. PostgreSQL accepted the function signature and body. This verifies SQL syntax and referenced source objects only; it does not install the function or exercise a real paid order. The HQ descriptor SQL has not been applied. GitHub returned no Actions workflow runs for the latest PR commit, so the Node test suite remains unverified in CI.


## Public-site intake and franchise-workflow clarification (2026-12-14)

The owner clarified the operating model: the public websites are acquisition and transaction entry points, while HQ is the shared work-coordination environment. A registered website/business should describe the operational parts it exposes; the Integration Registry maps those parts to job-based HQ apps, and the Work Router presents and assigns the resulting work. Do not create one monolithic business panel or duplicate each website's operational system inside HQ apps.

### What the current code and live registry establish

- App 73 (Integration Registry & Oversight) is the business-level connection and routing layer. It accepts a business description, records its parts, and routes each part to an HQ app kind.
- The shared Work Router reads the accepted parts and sends each app only the work belonging to its app number. It uses the existing `biz-bridge` and database permission functions.
- App 22 (Website Builder) separately supports creating a new client website or connecting an existing client-owned site. For an existing site, it verifies ownership and inspects the site's technology, pages, blog and shop integrations; it does not silently take over or modify the site.
- The live HQ registry currently contains one enabled business record, `mozlyt` / `MOZLYT`, with three parts: `orders` (Customer orders), `stock_orders` (Franchise stock orders), and `support` (Customer chats). This read-only check does not establish that two public websites are separately registered as distinct sources.
- The HQ registry record is business/API-oriented (door URL and accepted business description), while App 22 stores website connections. Do not assume that connecting a website in App 22 automatically creates a business-registry entry or routes its events; verify that handoff before claiming it is live.

### Keep the two commerce streams separate

The mózlyt source schema distinguishes:
- `orders`: customer-facing orders from the public commerce flow. This is the candidate source for customer sales reporting, subject to paid/completed-state, currency, discount, refund and delivery-fee rules.
- `franchise_product_orders` and `franchise_product_order_items`: franchise product supply requests, with separate order state, confirmed timestamp, amount and item quantities/prices. These are procurement / replenishment commitments, not automatically retail sales.
- `franchise_stock`: a franchise/product quantity record. Its operational meaning and reconciliation with stock movements still need verification before treating it as authoritative stock-on-hand.

A read-only status count found one cancelled, unpaid customer order and two franchise product supply orders (one confirmed, one rejected). There is no paid customer-order sample in the current source data. The existence of a confirmed franchise supply order must not be counted as a customer sale or as stock physically received.

### App 67 consequence

App 67 must keep its reporting inputs source-aware:
1. Customer sales reporting reads customer orders only, through a PII-free aggregate.
2. Franchise procurement / inbound commitments read franchise product supply orders separately, with their own state policy.
3. Inventory availability reads a verified stock ledger or reconciled snapshot, not the supply-order queue.
4. The two public-site acquisition channels may both create client, project, service, support, employee or commerce work; their parts must be routed to the owning HQ apps through accepted registry descriptions. App 67 must not become the intake system for all that work.

No production registry, website connection, source record, database schema, bridge, secret or deployment was changed during this clarification.


## Owner correction: public domains, franchise sales and HQ-only commerce connector (2026-12-14)

This section supersedes any earlier wording that treated mozlyt.com and lytmoz.com as two equivalent public storefronts or assumed that the franchise website was simply another customer-order channel.

### The two public domains have distinct commercial roles

- **mozlyt.com — mózlyt franchise acquisition and sales channel.** This public site markets the opportunity to join/subscribe to the mózlyt business. Franchise applications, subscriptions, franchise sales and the resulting franchise relationship are a revenue-generating business line for Lytmoz. The Franchise entry/button is a deliberate acquisition and sales path. HQ must record the prospect/customer, application or subscription, sale/payment, onboarding, franchise account and all subsequent franchise-related work in the appropriate owning apps.
- **lytmoz.com — Lytmoz public business/service channel.** This public site is open to the public to discover and request Lytmoz products, services and other offerings. It is an intake channel for client enquiries, orders, service requests and delivery work. Lytmoz employees process and fulfil that work through HQ, with tasks shared across the responsible teams and apps.

These domains are not interchangeable and should not be collapsed into a single generic storefront or lead source. Each event must retain its source domain/channel and its commercial purpose.

### E-commerce connector is privileged Lytmoz-operated capability

The HQ E-commerce connection that brings the mózlyt shop and service catalogue into the Lytmoz operation is controlled by authorised HQ users. It is not a default self-service entitlement for every franchise that buys or subscribes to the platform.

- The central Lytmoz operation may connect and manage its shop/service catalogue through the HQ-controlled E-commerce capability.
- A franchise receives access to that connector only if Lytmoz intentionally provisions a suitable Lytmoz dashboard/tenant and grants that capability. Do not infer entitlement merely from franchise ownership or platform purchase.
- Franchise users should otherwise receive their own scoped franchise workspace and the franchise-specific capabilities assigned to them, not the central Lytmoz commerce administration surface.
- Enforce this distinction in server-side roles, tenant/business scope and capability grants; hiding a menu item alone is not access control.

### Recommended HQ routing model

Keep the source channel, commercial line, customer relationship and work type as separate dimensions:

| Incoming event | Source / commercial line | Primary HQ ownership | Typical downstream work |
|---|---|---|---|
| Franchise enquiry/application | mozlyt.com / franchise sales | Leads or CRM + Franchise Management | Qualification, follow-up, application review, onboarding |
| Franchise subscription or sale | mozlyt.com / franchise revenue | Sales + Invoicing/Finance | Payment verification, contract/entitlement, franchise account |
| Franchise operational request | Franchise workspace / franchise account | Franchise Management + relevant job app | Support, training, inventory, purchasing or service delivery |
| Lytmoz product purchase | lytmoz.com / Lytmoz commerce | Sales + Invoicing | Fulfilment, delivery, customer support |
| Lytmoz service enquiry/request | lytmoz.com / Lytmoz services | CRM/Helpdesk + relevant service/project app | Quote or booking, assignment, execution, completion and feedback |
| Lytmoz marketing or website project | lytmoz.com / Lytmoz services | CRM + Projects/Marketing/Website apps | Discovery, scope, assignment, production, approval and delivery |

The Integration Registry should preserve each source domain/channel and its capability map, then route individual work types to job-based HQ apps. The Work Router should not turn either domain into one monolithic HQ module. App 73 remains the registry/routing layer; App 22 remains the website creation/connection capability; E-commerce remains a restricted central operating capability unless explicitly provisioned to a franchise tenant.

### Delivery and concurrency principle

Different requests should progress simultaneously in their owning workstreams. A client requesting a website, another requesting marketing, and a franchise prospect completing onboarding should not wait in one shared queue. HQ should create or update the correct records, assign work to the appropriate teams, expose dependencies and deadlines, and track delivery through completion. Shared visibility must not mean shared or unrestricted access to every business's data.

No production registry, tenant permission, website connection, customer record, franchise record, source data, bridge or deployment was changed by this clarification.
