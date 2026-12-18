# Apps 26 Inventory, 20 Point of Sale, 36 Expenses, debts (35) and Money (34): release 18 Dec 2026

Taken from the MOZLYT Inventory app (`mozlyt/Inventory-`, inventory.mozlyt.com) and rebuilt for HQ, as the owner approved.

## What moved over
| Inventory app | HQ |
|---|---|
| Products, prices, cost, margin, low-stock level | 26 Inventory · Products |
| Stock in, give to seller, seller returns | 26 Inventory · actions and Movements |
| Stock count with reason and history | 26 Inventory · Counts (a difference posts an adjustment) |
| Who's holding stock | 26 Inventory · Overview |
| Record a sale (cash, MoMo, pay later), customers by phone | 20 Point of Sale |
| Seller targets, cash held, hand-ins, savings | 20 Point of Sale · Overview, Sellers, My selling |
| Customers who owe, payments (never more than owed, never deleted, only cancelled with a reason) | 20 Point of Sale · Customers who owe, also under 35 Invoicing |
| Expenses (business or seller), quick daily list | 36 Expenses |
| Where the money is, profit, how the profit is shared | 34 Accounting · Money (read only) |

Not moved in this release: therapists, bookings, kit per session, therapist pay (later, with Appointments 13 and Payroll 8).

## New for HQ
- Staff roles: `pos.sell` (sellers see only their own sales and stock), `pos.manage` (sensitive), `inventory.view`, `inventory.manage` (reused), `expenses.record`, `expenses.approve` (sensitive). The Money overview uses the existing `finance.view`.
- Separation of duties: whoever records an expense never approves it, the owner included. Seller expenses and anything over the limit (default GH₵200) wait for approval.
- A seller cannot record their own hand-in or savings; only the owner sets the starting cash, adds money or changes the profit shares.
- Notifications: stock given, hand-in recorded, expense to approve, expense decided. Needs you: expenses to approve, overdue debts, low stock.
- Every action is written to an unchangeable money record (`hq_money_events`).

## Tests
- Database: `tests/db/stock_sales_money_test.sql` 80/80 on a private copy of live; every other DB suite unchanged.
- Browser: `tests/ui/stock_money_ui.py` 68/68 (owner phone and desktop, seller, approver, staff without access); all other suites unchanged apart from the 12 known stale-date checks.
- Contract: 272/272.

## Records from the Inventory app
Not moved yet. Next step: copy them into a test copy, check the totals match, then move with the owner's approval.
