# App 23 — independent commerce-shop registration and catalogue connection

## Decision

An eCommerce shop is a separate business registration from a public website. It is not a Website Builder platform record and does not require one to exist.

A website and a shop may intentionally share the same domain. The new commerce_shops domain uniqueness rule is scoped only to commerce shops; it does not add a cross-table uniqueness rule against Website Builder's connected_url.

## Implemented in this branch

- A separate commerce_shops registry with shop name, link slug, domain, client/organization references, catalogue provider, status and registration history.
- A shop registration form in the App 23 interface. New records start as pending_verification.
- DNS TXT ownership proof at _lytmoz-shop-verification.<domain>. The verification edge function queries a fixed Cloudflare DNS-over-HTTPS resolver and only marks a shop verified after an exact TXT value match.
- The browser cannot mark a shop verified directly. The trusted edge function alone can call the service-role-only ec_shop_mark_verified RPC.
- Verified Shopify and WooCommerce shops can be added as independent marketplace sources without a Website Builder website record. The existing market-sync reader is reused for their public catalogue.
- Existing Website Builder-connected shops continue to work through their original source path.

## Deliberate boundaries

- No provider passwords, private API credentials or store admin tokens are requested or stored.
- Automatic sync currently supports public Shopify products.json and the WooCommerce Store API. Manual/custom providers are not yet wired to a shop-owned listing editor or adapter.
- Product/service listings still belong to the App 23 marketplace catalogue; stock remains in Inventory and downstream orders/bookings/support/payments retain their job-app routing.
- Blog content is not imported into the commerce catalogue; it remains a separate Blog app concern.
- No checkout, payment collection, inventory ownership, orders, deployment or production release is added here.
- App 22 Website Builder behavior is unchanged.

## Migration order

Apply only after review and disposable-database testing:

1. app23-ecommerce.sql
2. app23-market-more.sql
3. app23-independent-shop-registry.sql
4. app23-independent-shop-verification.sql
5. app23-independent-shop-market-source.sql

Deploy supabase/functions/commerce-shop-verify after the SQL functions exist. This branch does not apply migrations or deploy the function.

## Acceptance cases

1. Register a shop on shop.example.com without creating a Website Builder record.
2. Register a Website Builder website on the same domain; both records coexist independently.
3. Reject a second non-archived commerce shop on the same normalized domain.
4. Show the DNS TXT record and keep the shop pending until the exact challenge is observed.
5. Verify the domain, add the shop as a marketplace source, and sync public Shopify/WooCommerce products or services.
6. Keep a shop separate from the Blog app and route connected work to Sales, Appointments, Helpdesk and Invoicing by job.
7. Ensure unverified shops cannot be attached as a sync source or used to fetch a catalogue.

This is code and migration proposals only. Nothing has been applied to either the live lytmoz HQ database or the separate mozlyt business database.
