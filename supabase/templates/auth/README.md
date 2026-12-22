# Lytmoz account emails (Supabase Auth templates)

Branded versions of the emails Supabase Auth sends for the Lytmoz project
(rfcyjjtujrgzneokjfmd). These files are the source of truth; Supabase only
uses them once they are pasted into the dashboard.

| File | Supabase template | Subject | Used by Lytmoz today |
|---|---|---|---|
| recovery.html | Reset password | Your Lytmoz password reset code | Yes: "Forgot password?" in HQ and the client portal |
| reauthentication.html | Reauthentication | {{ .Token }} is your Lytmoz confirmation code | Not yet |
| magic_link.html | Magic link | Your Lytmoz sign-in link | Not yet |
| confirmation.html | Confirm signup | Confirm your email for Lytmoz | Not yet (sign-ups are confirmed by the server) |
| invite.html | Invite user | You're invited to Lytmoz | Only if someone is invited from the Supabase dashboard |
| email_change.html | Change email address | Confirm your new Lytmoz email | Not yet |

Rules kept in every file:
- Links use only Supabase variables (`{{ .ConfirmationURL }}`); no web address is typed in.
- Codes use `{{ .Token }}`. HQ and the portal accept a typed reset code
  ("I have a reset code"), so a reset works even when the link can't open.
- No images, so nothing is blocked or tracked; the LYTMOZ wordmark is text.
- Support contacts are the ones in config.js and the website (info@lytmoz.com, WhatsApp +233 53 872 9743).

## Putting them live (owner's yes first)

1. Supabase > Authentication > URL Configuration:
   - Site URL: `https://lytmoz.com`
   - Redirect URLs: add `https://lytmoz.com/admin.html` and `https://lytmoz.com/portal.html`
   Why: auth logs show the Site URL is still `http://localhost:3000`, so reset
   links fall back to an address that doesn't open on a phone.
2. Supabase > Authentication > Emails > Templates: for each row above, paste
   the subject and the whole file.
3. Sender: emails only come from "Lytmoz HQ" (not "Supabase Auth") once a
   custom SMTP sender is set under Authentication > Emails > SMTP Settings.
   Supabase's built-in sender also only delivers to members of the Supabase
   team, so staff and clients outside it get no reset email until this is set.
4. Test: tap "Forgot password?" in HQ, check the email, type the code.
