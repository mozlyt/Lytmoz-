# Stage 2 report: nine-section governance foundation

**Branch:** `feature/governance-structure-recruitment` · **Date:** 17 Dec 2026
**Readiness:** Passed on an isolated copy. **Not applied to live**: that needs your separate authorization.

## Sequence
Stage 2 extends the existing structure (Stage 1 §1). It adds no second departments, teams or positions table.
- `governance_sections` references `org_levels`.
- `departments` and `positions` each gain a nullable `section_key`.
- New guards run before the existing triggers' effects are logged. `position_guard` (reporting loops), `log_positions`, `department_guard` and `department_parent_guard` are unchanged.

## Draft (what was built)
`supabase/migrations/20261217162313_gs_stage2_governance_sections.sql`:
- **`governance_sections`:** the nine keys in the agreed order (Founder to Workforce / Labor). Each section has the level range its offices may sit in: Board 1, Directors 1 to 2, Executives 2, Management 3, Administration 3 to 5, Supervision 4, Workforce 5. The table is readable by staff and the owner, and nobody can write to it directly.
- **Guards:**
  - A position's section must be switched on and match its level.
  - A team must belong to the position's department. If the department is left empty, it is filled in from the team.
  - Sections are never deleted.
  - A section can't be switched off, or have its level range narrowed, while records depend on it.
- **Reads:** `gs_sections()` and `gs_section(key)` supply the data for the Stage 3 dashboards. They run as the caller, so the existing read rules decide what each person sees. Only the owner sees the unclassified counts.
- **Owner-only writes:** `gs_classify`, `gs_apply_mapping` (all or nothing) and `gs_section_update`. Each needs the owner's sign-in code when that is switched on and a written reason, and records an entry in the append-only governance log.

## Audit
- **Found by the tests:**
  - Existing policies let `structure.manage` holders and some department heads edit positions and departments directly. Without a guard, they could set a section without the owner's approval and without leaving a governance record.
  - The Stage 1 report's A5 was wrong on this point and has been corrected.
- **Test copy:** it was rebuilt so it matches live. Three newer migrations were applied, checksum-verified against live's own SQL, along with four changes made outside the repository. The fingerprint matches live on columns, function bodies, triggers, row-level security and visitor-callable functions. Permission strings differ only by Supabase role names, and one chat policy is grouped differently but means the same.

## Repair
A column guard now refuses section changes made through the app anywhere except inside the owner's Classify functions. This applies to the owner too. Migrations and system jobs are unaffected. Tests cover a structure manager editing a position, a structure manager adding a position with a section, and the owner editing the table directly. All three are refused with plain-word reasons, while ordinary position edits still work.

## Recommendation
- **Ready for your review:** Stage 2 SQL, run on the copy only.
- **Blocked on you:**
  1. Approve or change the section mapping (Stage 1 report §5.4). Once Stage 2 is live, it is applied in one step with `gs_apply_mapping`.
  2. Authorize the live migration separately.
- **Next on the branch:** Stage 3, the nine section dashboards. They will extend the existing Organization screens, with Founder reusing the Owner screens and Board reusing the Board tab.

## Execution
Files:
- `supabase/migrations/20261217162313_gs_stage2_governance_sections.sql` (re-runnable; applied twice cleanly)
- `tests/db/gs_stage2_test.sql`
- `tests/db/fixtures/live_structure.sql`: live's 4 departments, 30 positions and 5 levels, with titles and links only and no personal data

There are no live database changes and no screen changes.

## Verification
| Check | Result |
|---|---|
| `gs_stage2_test.sql` (seed, no inferred classification, read access, closed writes, owner-only with reason and log, level and team guards, all-or-nothing mapping, section guard, sign-in code, dashboard data, function access) | **66 of 66** |
| The same test on the copy without Stage 2 | Stops: the section column doesn't exist (the test depends on Stage 2) |
| All 21 existing database suites, before and after Stage 2 | **Identical**, about 1,630 checks |
| `npm test` (source guards) | Passed |
| UI | No UI changes in this stage |
