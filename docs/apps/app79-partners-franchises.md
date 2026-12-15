# App 79 — Partners & Franchises

## Existing foundation inspected

The repository already contains the public-facing `/distributor-platforms/` service page, describing franchise, distributor and reseller storefronts, subscriptions and a MOZLYT example. It is marketing/lead-generation content, not an authenticated partner register or live distributor portal. No existing partner/franchise database module was found in the inspected source tree.

## Delivered in HQ

The new Owner / Founder workspace provides:

- A partner register for franchises, distributors, resellers, marketers and affiliates.
- Partner code, contact details, territory, parent partner, agreement status, relationship status and commission rate.
- Parent/child network hierarchy with a database guard against self-parenting and descendant cycles.
- Commission ledger entries with reference, amount, currency, period, entry type and review state.
- Summary counts and commission totals grouped by currency.
- Append-only commission and partner-event evidence.

## Security and accounting boundaries

- Access is restricted to active HQ staff and the explicit `partners.view`, `partners.manage` and `partners.commission` permissions.
- Tables have RLS enabled and direct table/sequence access revoked; access is through permission-checked RPCs.
- Commission entries and event history cannot be edited or deleted. Corrections must be recorded as a separate adjustment or reversal.
- Amounts are kept by currency; the workspace does not add GHS, NGN, USD or other currencies together.
- The commission state is an internal review record. Marking an entry paid is a manual status assertion, not proof of bank settlement or an executed payout.

## Not yet connected

This foundation does not provision external accounts or storefronts, collect subscriptions, calculate commission automatically from sales, manage legal document signatures, run franchise royalty billing, or transfer money. These require distinct integrations and reviewed financial/legal workflows. The existing distributor-platforms marketing page remains separate.

## Acceptance and deployment

- Run App 79 contract tests in CI.
- Apply the migration only to a disposable database first; verify constraints, recursive hierarchy checks, RPC permissions, RLS and append-only triggers.
- Test owner, partner-view-only and commission-only staff accounts.
- Validate currency totals, date handling, duplicate partner codes and attempted hierarchy cycles.
- No production database migration has been applied. No PR merge or deployment has occurred.
