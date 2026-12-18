# Security fix — empty-value permission checks (18 Dec 2026)

Owner approved ("Go ahead", 18 Dec 2026) after the Maintenance review found the pattern.

## The problem
In SQL, `x = me` is *unknown* (not false) when `x` is empty. `if not (… or unknown) then raise` does not raise, so four checks let people through when the column was empty:

| Function | App | Who got through | Live effect |
|---|---|---|---|
| `fl_log_add` | 9 Fleet | any staff member, on a vehicle with no driver | could log fuel/repairs (costs still waited for Expenses approval) |
| `pos_debt_pay` | 20 Point of Sale | a seller, on a store sale (no seller) recorded by someone else | could record debt payments |
| `work_act` (cancel) | Tasks | anyone who can see a task with no "assigned by" person | could cancel it (no such task on live) |
| `work_reassign` | Tasks | same | blocked anyway by the supervisor check (no such task on live) |

## The fix
Migration `…_fix_null_permission_checks.sql`: each function is the live definition with only that comparison wrapped in `coalesce(…, false)`. Grants unchanged.

## Tests
- `tests/db/null_permission_fix_test.sql`: on a copy of live **9/13** (the holes show); after the fix **13/13**. The driver, the selling seller and the owner can still do their own work.
- All 34 other DB suites unchanged. No screen change.

## Live release (18 Dec 2026)
- `20261218154416_fix_null_permission_checks` applied with owner approval. Before `ac255f48`; after `46a6ab66` = tested copy (656 functions, rls_off 0). The four functions keep the same callers (signed-in users only); live has no task without an "assigned by" person.
