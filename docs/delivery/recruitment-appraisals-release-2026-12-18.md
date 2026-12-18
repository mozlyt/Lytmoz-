# Wave B release 2 — Apps 5 Recruitment and 7 Appraisals (18 Dec 2026)

Owner approved the Wave B spec (18 Dec 2026) with the recommended choices (staff add candidates; no public Apply page yet).

## 5 Recruitment (`assets/recruitment-app.js`, panel `recruitment`)
- Jobs (optionally for a position; the department comes from it) and candidates: applied → screening → interview → offer → hired, or not hired / withdrew (a reason is required). Hired only after an offer.
- Interviews: free Jitsi link (or pasted https link, or in person); each interviewer gets a private Calendar entry and a notification; scorecards (skills, experience, attitude, communication 1–5 + recommendation) only by the panel, once, after the interview starts; immutable.
- Interviewers without a grant see only their own candidates ("My interviews").
- Hiring: HR marks hired → the owner is asked (notification + Needs you) to send the normal staff invitation (`rc_invite`, owner only, as invitations already are). The job closes when its openings are filled. Recruitment never creates accounts.
- Privacy: candidates not hired lose name, email, phone, CV link and notes 12 months after their application closed (`rc_purge`, monthly job `recruitment-purge`).
- Keys `recruitment.view`, `recruitment.manage`. Needs you: `ny_recruitment`.

## 7 Appraisals (`assets/appraisals-app.js`, panel `appraisals`)
- Cycles (period, self-review and manager-review due dates). Opening a cycle makes a review for each active staff member; reviewer = recorded manager, else department head, else the owner (HR can change it).
- Self-review → manager review (strengths, improve, comment, rating 1–5, at least one goal) → the person acknowledges. Facts beside each review: tasks done/overdue, attendance (present/late/absent), courses completed in the period.
- Only the person, their reviewer, HR (`appraisals.manage`, sensitive) and the owner see a review; the person sees the manager's part only once it is sent. A completed review cannot change.
- Needs you: `ny_appraisals`.

## Tests
- `tests/db/recruitment_appraisals_test.sql` 70/70; every other DB suite unchanged.
- `tests/ui/recruitment_appraisals_ui.py` 46/46 (owner phone + desktop, manager, staff); menu 92/92; regression suites unchanged; contract 272/272.
- Evidence: `docs/evidence/recruitment-appraisals/`.

## Live release (18 Dec 2026)
- `20261218090412_app5_7_recruitment_appraisals` applied with owner approval. Before `5f5901ec`; after `4c1c5bbd` = tested copy (628 functions, rls_off 0, nothing new open to anon). Scheduled job `recruitment-purge` (02:23 on the 1st of each month) created.
- Live read-only check as the owner: Recruitment opens (manage; positions and departments listed), Appraisals opens (manage; no cycles yet), Needs you works.
