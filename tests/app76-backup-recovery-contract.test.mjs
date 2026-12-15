import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const read = p => readFile(new URL(p, import.meta.url), 'utf8');

test('App 76 is grounded in the existing encrypted two-project backup workflow', async () => {
  const workflow = await read('../.github/workflows/database-backup.yml');
  const runbook = await read('../docs/operations/database-restore.md');
  assert.match(workflow, /db: \[lytmoz, mozlyt\]/);
  assert.match(workflow, /BACKUP_PASSPHRASE/);
  assert.match(workflow, /retention-days: 90/);
  assert.match(runbook, /Restore into a \*\*new\*\* Supabase project/);
  assert.match(runbook, /Storage files.*uploaded files are not in the dump/);
});

test('daily backup workflow runs on schedule and can be manually dispatched', async () => {
  const workflow = await read('../.github/workflows/database-backup.yml');
  assert.match(workflow, /schedule:/);
  assert.match(workflow, /cron: "41 2 \* \* \*"/);
  assert.match(workflow, /workflow_dispatch:/);
});

test('backup script executes the fail-closed preflight before database operations', async () => {
  const run = await read('../scripts/backup/run.sh');
  const preflight = await read('../scripts/backup/preflight.sh');
  assert.match(run, /bash "\$HERE\/preflight\.sh"/);
  assert.ok(run.indexOf('preflight.sh') < run.indexOf('Counting rows and fingerprinting live'));
  assert.match(preflight, /NAME must be lytmoz or mozlyt/);
  assert.match(preflight, /BACKUP_PASSPHRASE.*20 characters/);
  assert.match(preflight, /pooler\.supabase\.com/);
  assert.match(preflight, /docker info/);
});

test('preflight never prints connection URLs or backup passphrases', async () => {
  const preflight = await read('../scripts/backup/preflight.sh');
  assert.doesNotMatch(preflight, /echo\s+["'][^"']*\$(?:DB_URL|BACKUP_PASSPHRASE)|printf[\s\S]{0,100}\$(?:DB_URL|BACKUP_PASSPHRASE)|printenv|env\s*$/m);
  assert.match(preflight, /Credentials were not displayed/);
});

test('backup artifacts are encrypted and checksum verified', async () => {
  const run = await read('../scripts/backup/run.sh');
  const workflow = await read('../.github/workflows/database-backup.yml');
  assert.match(run, /--cipher-algo AES256/);
  assert.match(run, /sha256sum/);
  assert.match(run, /restore-prep\.sql/);
  assert.match(run, /compare\.py/);
  assert.match(workflow, /\*\.gpg/);
  assert.doesNotMatch(workflow, /upload-artifact[\s\S]{0,300}schema\.sql/);
});

test('restore preparation closes unsafe default grants before schema restore', async () => {
  const prep = await read('../scripts/backup/restore-prep.sql');
  const runbook = await read('../docs/operations/database-restore.md');
  assert.match(prep, /revoke all on functions from public, anon, authenticated, service_role/);
  assert.match(runbook, /restore-prep[.]sql.*must run before.*schema[.]sql/s);
  assert.match(runbook, /Never restore over a live project that still holds data/);
});
