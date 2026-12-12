# App 67 — Budgets & Forecasting: Profit Planner

**Status:** Design foundation only. This change does not include production UI, database migrations, live data access or deployment.  
**HQ placement:** App 67 — Budgets & Forecasting (Finance, Legal & ESG).  
**Named workflow:** Profit Planner. This is a workflow inside the approved Budgets & Forecasting app, not a new overlapping launcher app.  
**Primary outcome:** Turn a monthly profit target and selected catalogue products into a traceable price, sales, stock, purchasing-capital and staffing plan.

## 1. Institutional purpose

Profit Planner is a decision-support application. It works backwards from the owner's monthly profit objective, using verified product economics and actual operating constraints. It must not ask the owner to guess sales quantities as the first input, invent a selling price, or present an optimistic target as a forecast.

It coordinates other applications but does not take ownership of their records:

- **Connected eCommerce / Product Catalogue:** product identity, category, current listed selling price, source business and source reference.
- **Product cost source:** the authoritative, already-calculated variable / landed cost for each product. Read it; do not recalculate or add components already included.
- **Expenses / Finance:** monthly fixed and shared operating expenses, with period and source.
- **Inventory:** on-hand, reserved, available and confirmed incoming stock.
- **Purchase:** supplier, pack / batch constraints, lead time, purchase orders and acquisition requirements.
- **Sales:** actual orders and units sold, used later to compare plan with performance.
- **Planning / People:** staff availability, workdays and assignment of execution responsibilities.
- **Reports & Analytics:** approved performance summaries, not a second source of financial truth.

## 2. Owner journey

1. Open **Budgets & Forecasting → Profit Planner**.
2. Choose the planning month and business / connected shop.
3. Select product categories. The app lists products in those categories from the connected catalogue.
4. Select the products to include. Product identity, source, category, existing cost and current selling price are fetched from their owning source.
5. Enter the monthly profit target.
6. Review the expense total retrieved for the same business and month. Missing, stale or unclassified expenses are flagged; the app must not silently treat missing expenses as zero.
7. Review plan assumptions and product-specific selling capacity. The owner can accept verified historical productivity or enter a clearly labelled operating standard for a product where no history exists.
8. Generate scenarios and choose one for approval.
9. Review daily / weekly sales targets, staffing recommendation, stock gap, purchasing capital, price guidance and risks.
10. Approve the plan. Only then may the app create proposed work assignments or pass approved requirements to Purchase / Inventory. It must not place orders, change catalogue prices or commit spending automatically.

## 3. Source-of-truth and data integrity rules

### Product cost

- The authoritative product cost is the cost value already maintained by the product-owning application / connected catalogue.
- Preserve source record ID, source business, currency, cost amount, last-updated time and cost definition.
- Treat the existing cost as a complete variable unit cost when its source says it includes all acquisition-related variable components. Do not add purchase price, supplier freight, collection transport, customs or other components a second time.
- Do not infer cost from selling price, product name, marketplace price or another product.
- If cost is absent, invalid, in a different currency without a trusted conversion rate, or stale under the source's freshness policy, mark the product **Cost not verified** and exclude it from an approved calculation until resolved.
- Never overwrite or create a second competing cost field in the eCommerce listing merely to make Profit Planner work.

### Important repository finding / integration gate

The current HQ eCommerce implementation (assets/ecommerce-app.js and supabase/proposals/app23-ecommerce.sql) displays and synchronises a listing **price**, but its connected-source field map currently exposes identity, name, price, photo, category, description and status. The current marketplace listing model shown in that implementation does **not** expose a product cost field. The current MOZLYT HQ bridge description lists orders, franchise stock orders and support conversations; it does not define a product-cost catalogue feed.

A read-only inspection of the connected MOZLYT Supabase project (project ref ziaoopnwhmmrtnmeotia) adds an important detail:
- public.products has wholesale_price and suggested_price, but no explicit landed / variable unit-cost column.
- public.product_drafts has supplier_price, supplier_currency, ship_cost, other_cost, wholesale_price and suggested_price. In the current rows, only two drafts are linked to published products; ship_cost and other_cost are null across the draft records inspected.
- The two catalogue entries matching massage-gun names currently have null wholesale_price and suggested_price, and no linked product-cost draft was found for either.
- MOZLYT's public.product_wholesale.price is used by the franchise stock-order flow as the price charged to a franchise. It is a transaction / selling price, not evidence of acquisition cost, and must not be used as Vᵢ.
- The current Lytmoz HQ marketplace table public.market_items stores price, not cost.

This does **not** prove that the user's GH₵86 cost was never calculated or that no other system holds it. It does prove that the currently inspected product catalogue / marketplace records do not expose that GH₵86 as a verified source field. Also, wholesale_price must not be assumed to mean acquisition cost; its business meaning must be confirmed. Before live calculation is implemented, identify the exact authoritative record or source where the existing calculated cost lives, then establish a permission-scoped read contract for it. If the cost exists in another connected system, expose that existing value through the owning interface; do not duplicate the calculation in HQ. This is a required integration gate, not permission to guess or overwrite the cost.

### Selling price

- Read the current published / listed selling price as the first price reference; preserve its source and timestamp.
- Distinguish **listed price**, **recommended price**, **minimum viable price** and **owner-approved price**. They are not interchangeable.
- Do not silently change the eCommerce listing. Any price update is a separate, explicit owner-approved action through the owning catalogue workflow.
- If no reliable market reference or approved price rule exists, show price scenarios and request a decision rather than pretending a unique price can be derived from cost and target alone.

### Expenses

- Retrieve expenses for the selected business and planning month from the authoritative Finance / Expenses source.
- Separate fixed / shared operating expenses from variable per-unit costs. A cost already included in product unit cost must not also be counted as monthly overhead.
- Show every included expense line and its source. Identify one-off expenses, excluded items, tax, financing and owner withdrawals separately according to the accounting policy.
- If Finance data is not yet available to this app, allow a controlled owner-entered expense schedule with source note and date; label it as manually supplied and do not represent it as a synced Finance figure.

## 4. Calculation model

All amounts are stored and calculated in the source currency. The examples below use GH₵.

### 4.1 Required contribution

Let:
- **F** = verified monthly fixed / shared operating expenses.
- **T** = desired monthly operating profit.
- **R** = contribution required from product sales.

Formula: **R = F + T**

The app must show the expense total and target profit separately before showing their sum. The meaning of profit (for example, before tax, financing and owner withdrawals) must be explicit in the plan.

### 4.2 Product contribution at a candidate selling price

For product i:
- **Pᵢ** = candidate selling price per unit.
- **Vᵢ** = verified variable unit cost from the product's owning source.
- **CMᵢ** = contribution per unit.

Formula: **CMᵢ = Pᵢ − Vᵢ**

A product with zero or negative contribution cannot help cover expenses or reach the profit target at that price. Flag it; do not produce a misleading required quantity.

### 4.3 Single-product quantity

When one product is used and contribution is positive:

**Q = ceiling(R ÷ CM)**

Q is the whole number of units required. The app rounds up, then displays the resulting small surplus over the target.

### 4.4 Multiple-product quantity and product mix

For several products:

**Σ [Qᵢ × (Pᵢ − Vᵢ)] ≥ R**

There is no unique answer from the target and costs alone. The application must not invent a product mix or arbitrary contribution weights. It must use evidence and constraints such as:
- current and historical sales mix;
- enquiries, conversion and repeat-purchase evidence where available;
- current listed price and verified market price range;
- product-specific demand / capacity limits;
- available stock, replenishment lead time and supplier constraints;
- owner-approved strategic priority or minimum / maximum mix constraints.

If the evidence is insufficient, show clearly labelled low / base / high scenarios or ask for the missing decision. Do not call a hypothetical scenario a forecast.

### 4.5 Constant overhead recovery rate

If the owner wants one constant overhead recovery percentage across products, calculate it from the actual planned variable-cost sales base:

**B = Σ (Qᵢ × Vᵢ)**

**Overhead recovery rate = F ÷ B**

If the rate is intended to cover both expenses and the profit target, show a separate **total contribution loading rate**:

**Total contribution loading rate = (F + T) ÷ B**

These rates must not be confused with a markup percentage or gross margin. The app must show the denominator and the underlying planned quantities, because the rate cannot be determined from monthly expenses alone. If B is unknown, the rate is not yet calculable.

### 4.6 Price guidance

Where the planned whole-unit quantity is supported by demand / capacity evidence, the minimum average price required for one product is:

**Minimum price = V + (F + T) ÷ Q**

For multiple products, price guidance depends on the selected mix and each product's constraints. Compare the calculated minimum with the current listed price and verified market range. If the required price exceeds a credible market ceiling, mark the scenario infeasible rather than forcing a price.

The owner may also choose an approved markup policy. If so, label it as a policy choice, not a mathematically discovered fact.

## 5. Reference calculation: massage gun

This is the agreed regression example, not a substitute for live source data:

| Item | Value |
|---|---:|
| Verified variable unit cost | GH₵86 |
| Candidate selling price | GH₵172 |
| Contribution per unit | GH₵86 |
| Monthly expenses | GH₵10,000 |
| Target monthly profit | GH₵10,000 |
| Required contribution | GH₵20,000 |
| Required whole units | 233 |
| Contribution at 233 units | GH₵20,038 |
| Amount above target | GH₵38 |

The price is twice the unit cost (a 100% markup on cost). That does **not** mean overhead itself is 100%. At 233 units the variable-cost sales base is GH₵20,038, so the overhead recovery rate is approximately 49.91%; the total contribution loading required is approximately 99.81%. This distinction must be taught in the interface to prevent future formula confusion.

## 6. Execution capacity and staffing engine

Staffing is a first-class output of the plan. It is calculated after required units and product-specific productivity are known.

For each product, maintain a transparent productivity standard:
- units one fully productive person can sell / deliver in one working day or one defined five-day workweek;
- role and work type (for example, prospecting, selling, demonstrations, packing or delivery);
- working days in the planning month;
- expected productive time, leave and known availability;
- source: measured historical performance, manager-approved standard or provisional assumption;
- effective date and review date.

Never assume that one person's productivity is identical across products. A massage gun, treadmill and massage chair may have different sales cycles, demonstrations, delivery effort and customer follow-up.

### Capacity calculation

For a weekly standard:

**Monthly capacity per person = weekly units per person × planning weeks**

**Required people = ceiling(required monthly units ÷ monthly capacity per person)**

The preferred calculation uses the actual work calendar and days available, not an unqualified assumption that every month has exactly four weeks.

Also calculate:
- total units required per working day;
- units per person per day;
- units required per week;
- total team capacity;
- spare capacity or shortfall;
- staffing recommendation and confidence level.

### Massage-gun staffing illustration

Using a four-week month and the example productivity range:

| Per-person output in 5 days | Monthly capacity per person | People for 233 units |
|---:|---:|---:|
| 24 per week | 96 | 3 |
| 30 per week | 120 | 2 |

For 20 working days, 233 units require an average of 11.65 units per day (operational target: at least 12). At 30 units per person per five-day week, two people provide 12 units per day and 240 units over four weeks. At 24 per person per week, two people provide only 9.6 units per day combined; three are required.

These are scenario outputs using the stated assumptions, not a claim that actual staff will achieve those rates. The app must display the assumption beside every recommendation.

### Team recommendation

- Show the staffing ladder from 1 through 10 people.
- For each team size, show monthly capacity, daily team target, utilisation and whether the target is met.
- Select the smallest team size that meets the target without exceeding the approved utilisation / workload limit.
- If 10 people are insufficient, continue calculating and recommend the next required number; do not cap the recommendation at 10.
- If actual employee availability is connected, recommend named assignments only within their permissions and availability. Otherwise show role counts, not invented employee names.
- For a mixed-product plan, allocate staff workload by product-specific effort / throughput. Do not count the same person's full capacity against several products simultaneously.
- Separate headcount needed to generate sales from headcount needed to fulfil, pack or deliver orders if the workflow requires different roles.

### Execution hand-off

After owner approval, create proposed work packages for Planning / People with:
- product and quantity target;
- daily and weekly targets;
- assigned role / person (if authorised);
- start and end dates;
- evidence of completion (orders, paid units, delivery proof as appropriate);
- reviewer and escalation route.

Sales actuals update progress. The app should show planned versus actual and recalculate the remaining daily run rate without silently changing the approved target.

## 7. Stock and purchasing capital

Stock is downstream of the sales plan, never the starting assumption.

For each product:

**Required purchase quantity = max(0, planned sales + approved safety stock − available stock − confirmed incoming stock)**

Available stock must account for reservations and damaged / unavailable units. Safety stock must be an explicit policy or evidence-based calculation from demand variability and lead time; never add an unexplained buffer.

Purchasing capital is calculated from the authoritative acquisition cost and supplier pack / batch constraints. Avoid adding freight or collection costs again if they are already included in the authoritative unit cost. Where batch fees are fixed per order rather than per unit, show the batch-level amount separately and allocate it only once.

Do not create a purchase order or commit money until the owner approves it.

## 8. Scenario and feasibility controls

Each scenario must display:
- source product cost and freshness;
- current listed price and its source;
- recommended / minimum price and pricing rule;
- required units and contribution;
- demand evidence and confidence;
- staffing requirement and capacity assumptions;
- stock gap and incoming supply;
- purchase capital;
- expense coverage and target-profit result;
- risks and unresolved data.

Scenario statuses:
- **Feasible:** all critical data is verified and market, demand, capacity, stock and supplier constraints are met.
- **Conditional:** a target can work only if named assumptions or actions are achieved.
- **Not feasible:** the target cannot be met under the current verified constraints.
- **Insufficient data:** one or more critical sources are missing or unverified.

Never present a mathematically possible price as commercially feasible without demand / market evidence.

## 9. Permissions, audit and approvals

- Owner / authorised finance role can create, edit and approve plans.
- Staff see only approved work packages assigned to them and the product / quantity detail required to execute.
- Staff cannot change source costs, expense totals, approved targets or approved prices from Profit Planner.
- Every plan stores its input snapshot, source references, formula version, assumptions, scenario results, author, reviewer, approval time and change history.
- Re-running a plan creates a new version; it must not silently rewrite an approved historical plan.
- Read access to a connected business's private cost data is explicitly permission-scoped. A public product listing is not authority to read private costs.
- Any future write-back to another app requires an explicit owner action and an audit event.

## 10. Required interface

The first screen should be calm and guided, not a wall of formulas:

1. **Plan setup:** business, month, product categories / products, monthly profit target.
2. **Verified inputs:** product cost, listed price, monthly expenses, stock and data freshness.
3. **Plan result:** target contribution, price guidance, units to sell, daily / weekly run rate.
4. **People and execution:** staffing ladder 1–10+, per-person workload, team plan and assignments.
5. **Supply requirements:** available stock, purchase quantity, capital and lead-time warning.
6. **Scenario comparison:** feasible / conditional / not feasible with explanations.
7. **Approval and monitoring:** versioned plan, approval, planned-versus-actual.

Use progressive disclosure for formula details: every number has a plain-language explanation and a source link. Keep the experience responsive on phone and desktop, consistent with HQ's existing design system.

## 11. Build sequence and acceptance gates

### Gate A — source audit (must pass before live calculations)
- Identify the exact connected catalogue and product-cost source.
- Prove the field contains the already-calculated variable unit cost, its currency and its included components.
- Verify source identity, permissions, sync freshness and error behaviour.
- Identify the authoritative monthly expense source.
- Identify inventory and incoming-stock interfaces.
- Confirm whether current eCommerce listed prices are the approved selling-price reference or only marketplace display prices.

### Gate B — calculation engine
- Implement pure, deterministic calculations with decimal-safe money arithmetic.
- Add unit tests for rounding, zero / negative contribution, multiple currencies, missing values, expense overlap, four-week and calendar-based capacity, team sizes 1–10 and greater than 10.
- Include the GH₵86 / GH₵172 / GH₵20,000 / 233-unit regression test.
- Prove that source cost components are never counted twice.

### Gate C — HQ workflow
- Add the Profit Planner workflow under App 67 — Budgets & Forecasting.
- Read source records through permission-scoped interfaces.
- Build guided setup, scenario results, staffing ladder, stock / capital calculation, approval and version history.
- Do not create a second product catalogue, expense ledger, inventory ledger, staff directory or purchase-order system.

### Gate D — cross-app execution
- Only after approved contracts and permissions exist, create proposed work in Planning / People and purchasing requirements in Purchase / Inventory.
- Validate idempotency, audit events, failures, retries and rollback behaviour.
- Run desktop and mobile browser tests and role-based access tests.

### Acceptance criteria
1. Owner can select categories and products from the connected catalogue without re-entering product details.
2. Existing authoritative product cost is read exactly as stored, with source and freshness shown.
3. Missing cost never becomes zero and never gets guessed.
4. GH₵86 cost and GH₵172 price produce GH₵86 contribution and 233 required units for GH₵20,000 required contribution.
5. At 24 units/person/week, 233 units over four weeks recommends three people; at 30, it recommends two.
6. Staffing recommendations continue above ten when required.
7. A worker's capacity is not double-counted across product lines.
8. Stock requirements subtract available and confirmed incoming stock and apply only an approved safety-stock rule.
9. Purchase capital does not double-count cost components.
10. No price, stock, purchase order or staff assignment is changed without the appropriate approval.
11. Every plan is reproducible from its saved inputs, assumptions, sources and formula version.
12. The interface distinguishes verified facts, owner choices, assumptions and scenario outputs.

## 12. Explicit non-goals

- Do not replace or duplicate the connected product catalogue.
- Do not turn the eCommerce marketplace's public listing price into a product cost.
- Do not make up market prices, demand, staff productivity or monthly expenses.
- Do not guarantee sales merely because a target quantity is mathematically calculated.
- Do not automatically place orders, publish new prices, spend money or assign named staff.
- Do not create a separate launcher app if App 67 can own this workflow without overlap.
