# Wave D release 3 — App 24 Blog and App 25 Forum (18 Dec 2026)

Owner approved the D3 plan (18 Dec 2026, "Go ahead").

## 24 Blog (HQ panel `blog`; public page `blog/index.html`)
- The owner and staff with `blog.manage` write posts in HQ: title, web address (made from the title if left empty), summary, text, byline and cover picture. Posts are Drafts, Published or Hidden. Every change is recorded in History.
- **Public page lytmoz.com/blog:** lists published posts, 12 at a time, with "More articles". Each post is at `/blog/?p=<web address>`, with its own page title, description, social-share tags and article data for search engines. An unknown address says "Article not found" and isn't indexed. Added to the sitemap and the page footer.
- **Text formatting** (`assets/blog-format.js`, shared with the forum): blank line = new paragraph, `## ` = heading, `- ` = list, `**bold**`, `[text](https://…)` links only. Everything else is escaped, so a script typed into a post shows as text.
- **Cover pictures:** a new public storage area `blog-images` (JPG, PNG, WebP; 5 MB each). Only blog managers can add or remove pictures, and only under an existing post's folder.
- **What visitors can reach:** `bg_public_list` and `bg_public_post` return published posts only, without staff names or record ids. HQ already had public functions (e.g. the market pages); these two are the only new ones.

## 25 Forum (HQ panel `forum`; portal view `community`, `assets/forum-portal.js`)
- **Members:** clients, and partners linked to an account whose partnership is active. Prospect partners and staff without the key can't use it.
- In the portal, under More → Community: topics in 5 categories (General, Websites, Apps & systems, Marketing, Running a business), pinned topics first, "+ Ask a question", replies.
- **Privacy:** members are shown as first name and initial (e.g. "Kofi C."), and partners are marked "· partner". No emails or account ids are sent to other members.
- **Team (owner + `forum.moderate`):** in HQ, tabs Waiting / All topics / Hidden. The team can reply as "Lytmoz team · Name", post announcements, pin, lock, and hide or show topics and replies. Hiding needs a reason, which the author sees.
- Locked topics take no member replies. Members can post at most 10 times an hour; the team has no limit. Posts are never deleted, only hidden. Moderation is recorded with its reason.
- Needs you shows "Forum topics waiting for an answer: N" to the team.
- Note: a partner whose linked account is a staff-type account signs in to HQ, not the portal, so would not see Community. Partner accounts are normally client accounts.

## Tests
- `tests/db/blog_forum_test.sql` 59/59 on a private copy of live. Covers who can write; drafts and hidden posts never reaching visitors; no staff data in public output; cover-picture storage rules; forum membership (client, active partner, prospect partner, staff); names; moderation; hidden topics; locks; the hourly limit; posts never deleted; access. The 40 other DB suites are unchanged.
- `tests/ui/blog_forum_ui.py` 90/90: HQ owner on phone and desktop; staff menus; the public blog page (formatting, a script shown as text, page data, not-found, empty); portal Community for a client and for the client whose topic was hidden. Contract tests 272/272; all 20 browser suites pass.
- Evidence: `docs/evidence/blog-forum/`.
