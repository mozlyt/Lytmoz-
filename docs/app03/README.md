# App 03 · CEO & Executive Management: verification evidence

Evidence pack (report, gap register, permission matrix, diagram, task list, checklist, decisions, next milestone):
https://claude.ai/artifact/8nvNqfL28MRdaTt88DyZzX

Status on 10 Dec 2026 (main a170e3b): no App 03 specification yet; 15 of 36 authority rules hold in the database.

## Acceptance tests (private copy only, never production)

- `tests/db/app03_authority_probe.sql`: 36 rules, run as each role inside a rolled-back transaction.
  PASS = the database already behaves as App 03 needs; FAIL = a gap (G-xx in the pack).
- `tests/db/app03_cycle_race.sh <scratch-db>`: two simultaneous position edits; prints FAIL while the loop guard has no lock.

Run against a database restored from the live structure with the live default rights, e.g.

    psql -d <copy> -f tests/db/app03_authority_probe.sql
    sh tests/db/app03_cycle_race.sh <scratch copy>

No code, policy or migration is changed by this branch.
