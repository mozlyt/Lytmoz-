# Lytmoz HQ authentication email branding

This folder contains the customer-facing Supabase Auth email templates for Lytmoz HQ.

## Password recovery template

Paste the complete contents of [recovery.html](./recovery.html) into:

Supabase Dashboard → HQ project (`rfcyjjtujrgzneokjfmd`) → Authentication → Email Templates → Reset Password.

The template uses Supabase's `{{ .ConfirmationURL }}` variable. Keep that variable intact: Supabase must generate and validate the one-time recovery link.

The HQ application already handles the recovery callback at `/admin.html` and presents the Lytmoz-branded new-password form. The recovery request redirects to the current HQ origin and pathname.

## Required sender configuration (dashboard/provider step)

The HTML template changes the message appearance, not the SMTP envelope or sender identity. To remove “Supabase Auth” as the sender:

1. Verify a sending domain with an email provider (recommended: a dedicated mail subdomain such as `mail.lytmoz.com`).
2. Publish the provider's SPF and DKIM DNS records, and configure DMARC for the domain.
3. In Supabase Dashboard → Project Settings → Authentication → SMTP Settings, enable custom SMTP and enter the provider's SMTP host, port, username, password, and sender details.
4. Set the sender name to `Lytmoz` and the sender address to a verified mailbox such as `no-reply@mail.lytmoz.com`.
5. Send a real recovery email to an account you control and verify sender, branding, link destination, expiry, and successful password update.

Do not put SMTP credentials, API keys, or private DNS/provider tokens in this repository, frontend code, or this document. The sender address must be verified by the selected provider before use. Until custom SMTP is configured, Supabase may continue to deliver the email using its default sender even when the branded template is installed.

## Rollout scope

Apply the same Lytmoz visual identity to the other enabled Auth templates (confirm signup, invite user, magic link, change email, and reauthentication) when those flows are used. Use the correct Supabase template variable for each event; do not copy the recovery link variable into unrelated templates.

## Safety

- Never remove or rewrite Supabase's signed action URL.
- Never expose a service-role key or SMTP secret to the browser.
- Keep redirect URLs restricted to the Lytmoz HQ domains in Supabase Auth URL Configuration.
- Test with an account you control; do not create fake production staff records.
