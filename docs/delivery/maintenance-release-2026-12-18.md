# Wave C release 2 — App 31 Maintenance (18 Dec 2026)

Owner approved the plan (18 Dec 2026): fault reports, assignment, regular servicing with reminders, repair costs to Expenses, keys `maintenance.view` / `maintenance.manage`.

## 31 Maintenance (`assets/maintenance-app.js`, panel `maintenance`)
- **Fault reports:** any staff member reports a fault on an item from the Fixed Assets register (App 68, items in use only) or a described place or thing ("Air conditioner, room 2"), with urgency low / normal / urgent. Maintenance managers and the owner are notified (urgent as high priority) and asked in Needs you to assign it.
- **Jobs `MT-0001…`:** a manager assigns the job to any active staff member, who is notified and sees "Fix: …" in Needs you. The assignee (or a manager) starts it and marks it fixed with what was done and an optional cost. The reporter is told when it is fixed or closed. Only a manager can close a report without fixing it (reason required). Finished jobs are final and jobs are never deleted.
- **Costs:** a repair or service cost becomes a pending business expense (category Maintenance) for the normal Expenses approval.
- **Regular servicing:** a task repeated every 1–1825 days for an item, optionally for a named person. Reminders in Needs you from 7 days before it is due (to the named person, or to managers when nobody is named). Recording a service keeps it as a finished service job and moves the next due date on. Plans can be switched off.
- **Who sees what:** `maintenance.view` sees all jobs and plans; `maintenance.manage` also assigns, closes and plans. Everyone else sees only the jobs they reported or were given and their own servicing ("My jobs", "My reports").
- **No duplicates:** items come from Fixed Assets; vehicles are serviced in Fleet (the app links there).
- Names use `mn` everywhere (functions `mn_…`, tables `hq_mn_…`, screen root `mn-root`, buttons `data-mn-…`) because Meetings (App 70) already uses `mt`. The regression caught both clashes before release; a DB check now confirms Meetings is untouched.
- Shared frame: `F.list` (rows without the Needs-you heading) for lists inside sections; Purchase's Low stock uses it too.

## Tests
- `tests/db/maintenance_test.sql` 58/58; every other DB suite (33) unchanged on the new copy.
- `tests/ui/maintenance_ui.py` 44/44 (owner phone + desktop, manager, technician with no grant, reporting staff); one-row 92/92; menu 98/98; all 13 browser suites pass; contract 272/272.
- Evidence: `docs/evidence/maintenance/`.

## Live release (18 Dec 2026)
- `20261218132506_app31_maintenance` applied with owner approval. Before `89f9c06f`; after `ac255f48` = tested copy (656 functions, 185 triggers, rls_off 0, nothing new open to anon). Meetings (`mt_context`) unchanged on live.
- Live read-only check as the owner: Maintenance opens (view + manage; 2 staff to assign; no Fixed Assets items yet, so faults are described), Meetings still opens, Needs you works.
