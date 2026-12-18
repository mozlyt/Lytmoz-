# Wave B release 1 — Apps 8 Payroll and 9 Fleet Management (18 Dec 2026)

Owner approved the Wave B spec (18 Dec 2026) with the recommended choices: deduction rules set by the owner only, off
until switched on (PAYE added per payslip); therapists become HQ staff with contracts.

## 8 Payroll (`assets/payroll-app.js`, panel `payroll`)
- A pay run per month and currency, built from each active contract with pay (Employees & Contracts). Monthly pay as is; annual ÷ 12; weekly × 52 ÷ 12; daily × 22; hourly × weekly hours (40 if none) × 52 ÷ 12. The job title comes from the employee record.
- The preparer (`employees.pay_manage`) adds lines (bonus, overtime, advance repaid, PAYE), changes basic pay with a reason, or leaves someone out with a reason. Lines from rules follow the rules.
- Deduction rules (`hq_pay_rules`): owner only; employee side reduces take-home, employer side is shown as Lytmoz's extra cost. Off until switched on.
- Approval (`payroll.approve`, sensitive, new): never the preparer; GHS runs above the owner's limit (default GH₵10,000) and runs in other currencies need the owner.
- Paying: HQ sends no money. Each payslip is marked paid with the MoMo/bank reference; GHS pay becomes an approved business expense ("Payroll") in Money, decided in the run approver's name. A paid payslip cannot change. The person is told.
- Every staff member sees their own payslips (approved or paid runs) under "My payslips".
- Needs you (`ny_payroll`): runs to approve; approved runs to pay.

## 9 Fleet Management (`assets/fleet-app.js`, panel `fleet`)
- Vehicles (plate unique ignoring case/spaces), kind, status, driver, odometer, insurance, roadworthiness, next service (date or km).
- Logs: fuel, mileage, service, repair, incident — by a fleet manager or the vehicle's own driver; odometer never goes back; logs cannot be edited. Fuel/service/repair costs become pending Expenses (normal approval). Incidents notify fleet managers and the owner.
- Driving licences: class and expiry only (never the number).
- `hq_delivery_jobs.vehicle_id`: a delivery can name the vehicle (`fl_link_delivery`).
- Needs you (`ny_fleet`): insurance/roadworthiness within 14 days, service due, licences within 30 days — to managers and the driver concerned.
- Keys `fleet.view`, `fleet.manage` (new). Drivers need no grant ("My vehicle" button via `fl_mine`).

## Tests
- `tests/db/payroll_fleet_test.sql` 76/76; every other DB suite unchanged.
- `tests/ui/payroll_fleet_ui.py` 56/56 (owner phone + desktop, preparer, staff, driver); menu 88/88; regression suites unchanged; contract 272/272.
- Evidence: `docs/evidence/payroll-fleet/`.

## Live release (18 Dec 2026)
- `20261218083809_app8_9_payroll_fleet` applied with owner approval (the first approval prompt timed out unanswered; nothing was applied then). Before `dc8ac5ea`; after `5f5901ec` = tested copy (600 functions, rls_off 0, nothing new open to anon).
- Live read-only check as the owner: Payroll opens (can prepare; GHS contracts; 1 active staff member has no pay in an active contract), Fleet opens (no vehicles yet), Needs you works.
