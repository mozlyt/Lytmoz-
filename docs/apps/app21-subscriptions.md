# App 21 — Subscriptions foundation

This first increment establishes a deterministic subscription-plan and lifecycle domain module.

## Included
- Validated recurring plans with integer minor-unit prices and explicit currency.
- Daily, weekly, monthly and annual billing intervals.
- Trial scheduling and calendar-safe month/year boundaries.
- Active, trialing, past-due and canceled lifecycle transitions.
- Cancellation immediately or at the end of the current period.
- Pure period advancement that changes schedule only.

## Explicit boundaries
This is not a live billing system. It does not collect payment credentials, charge customers, retry failed payments, issue invoices, apply tax, write subscription records, or provision entitlements. Payment and persistence states remain explicit and unprocessed.

## Release gates
Before a production subscription workflow is built, the owner must approve the payment-provider contract, invoice ownership (App 35), tax rules, entitlement/plan access mapping, retry/dunning policy, cancellation/refund rules, and the subscription persistence/RLS model. No production database changes or deployment are part of this increment.
