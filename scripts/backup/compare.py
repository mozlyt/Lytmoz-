"""Compare live with the restored throwaway copy and write a plain-words report.

Usage: python3 compare.py <name> <before_counts> <after_counts> <live_fingerprint> <restored_fingerprint> <live_bytes> <report.md>
Exit code 1 when the backup is not good: a table lost rows, a table is missing, or the structure differs.
Rows added on live between counting and dumping are fine (live keeps working while the backup runs).
"""
import sys

FREE_PLAN_BYTES = 500 * 1024 * 1024


def table(path, cols):
    out = {}
    for line in open(path, encoding="utf-8"):
        parts = line.rstrip("\n").split(" ")
        if len(parts) >= cols and parts[0]:
            out[parts[0]] = parts[1:cols]
    return out


def main(name, before, after, live_fp, rest_fp, live_bytes, report):
    b, a = table(before, 2), table(after, 2)
    lf, rf = table(live_fp, 3), table(rest_fp, 3)
    problems, notes = [], []
    for t, (n,) in sorted(b.items()):
        if t not in a:
            problems.append(f"`{t}` is missing from the restored copy ({n} rows on live).")
        elif int(a[t][0]) < int(n):
            problems.append(f"`{t}` lost rows: {n} on live, {a[t][0]} restored.")
        elif int(a[t][0]) > int(n):
            notes.append(f"`{t}`: {int(a[t][0]) - int(n)} rows were added on live while the backup ran.")
    # structure: columns, triggers, policies, functions and who may run them must match exactly; RLS must stay on everywhere
    for k in ("col", "trg", "pol", "fnbody", "fnexec", "tblacl", "rls_off", "anon_definer"):  # fnexec includes every function's access list
        if lf.get(k) != rf.get(k):
            problems.append(f"Structure check `{k}` differs: live {' '.join(lf.get(k) or ['missing'])}, restored {' '.join(rf.get(k) or ['missing'])}.")
    size = int(open(live_bytes).read().strip() or 0)
    share = size / FREE_PLAN_BYTES
    size_line = f"{size / 1048576:.1f} MB of the free plan's 500 MB ({share:.0%})."
    if share >= 0.95:
        problems.append("The database is above 95% of the free plan limit: " + size_line)
    elif share >= 0.8:
        notes.append("Warning: the database is above 80% of the free plan limit.")
    rows = sum(int(v[0]) for v in b.values())
    ok = not problems
    with open(report, "a", encoding="utf-8") as f:
        f.write(f"## {name}: {'backup good' if ok else 'BACKUP PROBLEM'}\n\n")
        f.write(f"- Restored into a fresh Supabase database and checked: {len(b)} tables, {rows} rows.\n")
        f.write(f"- Structure (columns, triggers, policies, functions, permissions, row-level security): {'identical to live' if not any('Structure' in p for p in problems) else 'DIFFERENT'}.\n")
        f.write(f"- Size: {size_line}\n")
        for p in problems:
            f.write(f"- **Problem:** {p}\n")
        for n in notes:
            f.write(f"- {n}\n")
        f.write("\n")
    print(("OK " if ok else "FAIL ") + name, *problems, sep="\n")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:8]))
