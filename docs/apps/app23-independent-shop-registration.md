# App 23 — independent commerce-shop registration

## Decision
An eCommerce shop is a separate business registration from a public website. It is not a Website Builder platform record and does not require one to exist.

A website and a shop may intentionally share the same domain. The new commerce_shops domain uniqueness rule is scoped only to commerce shops; it does not add a cross-table uniqueness rule against Website Builder's connected_url.

## What this foundation adds
- commerce_shops stores the shop's own name, link slug, domain, optional client/organization, catalogue provider and optional public catalogue URL.
- New registrations start as pending_verification. Registering a domain is not proof of ownership and does not publish the shop.
- commerce_shop_events records append-only registration history.
- ec_shop_register(jsonb) and ec_shop_list() are permission-gated RPCs using the existing eCommerce manager/viewer checks.
- Archived shop domains can be registered again; active/pending/verified/paused shop records retain domain uniqueness.

## Not implemented by this foundation
- Domain verification (DNS/HTTP challenge), provider credential handling or private API access.
- Connecting the new shop record to market_sources and market_items; the current App 23 source picker still lists verified Website Builder-connected Shopify/WooCommerce sites.
- Orders, checkout, inventory ownership, payment collection, blog routing, deployment or production release.
- App 22 Website Builder behavior is not changed.

## Acceptance cases for the next integration step
1. Register a shop on shop.example.com without creating a Website Builder record.
2. Register a Website Builder website on the same domain; both records coexist independently.
3. Reject a second non-archived commerce shop on the same normalized domain.
4. Keep the shop pending until the `_lytmoz-shop-verification` DNS TXT challenge is observed.
5. After verification, attach Shopify/WooCommerce as a marketplace source and sync products/services.
6. Route products/services to App 23 catalogue and Blog separately to the Blog app.
7. Allow the shop to become a marketplace source without requiring a website registration.
8. Ensure connected shop orders/bookings/support/payments route to Sales/Appointments/Helpdesk/Invoicing respectively.

This is a migration proposal only. It has not been applied to either Supabase project.
