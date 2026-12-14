# App 79 — Partners & Franchises

**Department:** Sales, Marketing & Web  
**Status:** First operational screen implemented on branch; existing backend foundation merged previously.  
**Primary purpose:** Give authorised HQ staff one place to handle partner/franchise work routed from connected businesses.

## Existing foundation (already merged)

PR #51 merged the shared connected-business foundation. It:
- registers App 79 in `gov_applications`;
- defines the `partners` work kind routed to App 79;
- defines the `partners.manage` permission;
- includes partner work in the shared Work Router contract;
- enforces access through database functions and permission checks.

The merged PR reports its disposable-copy foundation suite as 114/114, bridge end-to-end as 38/38, door tests 50/50, UI tests 80/80, menu tests 40/40 and npm tests 48/48. Those are PR-reported historical results, not tests run for this new screen.

## Screen delivered in this branch

The HQ route mounts the existing shared Work Router for app number 79. It displays only partner work whose connected-business part is mapped to the `partners` work kind and for which the signed-in person is authorised by `bz_who()`. The shared queue supports the existing router views, source-business context, item detail, assignment, handoff, notes, escalation and history according to database permissions.

Staff navigation is shown only when `bz_who()` reports a permitted part for App 79. The server remains authoritative; hiding a menu item is not an access-control boundary.

## Data ownership boundaries

- **CRM (18):** prospect and lead acquisition, qualification and nurture.
- **Partners & Franchises (79):** operational work about established franchisees, marketers, distributors and other partner relationships, when a connected source routes that work here.
- **Sales (19):** orders and commercial order execution from connected businesses.
- **Subscriptions (21):** recurring subscription records and renewal billing.
- **Invoicing / Finance:** invoices, payment confirmation and financial ledger records.
- **Contacts (45):** directory/contact references; App 79 must not create a competing contact master.
- **Integration Registry (73):** connected-business descriptions, part mapping, connection status and oversight; App 79 consumes routed work and does not manage secrets or connection configuration.

A franchise enquiry from **mozlyt.com** remains an acquisition lead until it is qualified and accepted through the relevant sales/approval workflow. A public service request from **lytmoz.com** remains client intake and is handled through Projects & Tasks. Neither should be silently converted into an App 79 partner record merely because the word “franchise” or “partner” appears in its content.

## Current limitation

This screen is a routed-work queue, not yet a complete partner relationship-management system. It does not independently create partner agreements, calculate commissions, provision franchise tenants, manage franchise subscriptions, or replace CRM. Those capabilities require explicit lifecycle decisions, source-of-truth mapping and separate acceptance tests before being added.
