import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const read = p => readFile(new URL(p, import.meta.url), 'utf8');

test('App 76 archives database and Supabase Storage for both projects', async () => {
  const workflow = await read('../.github/workflows/database-backup.yml');
  const run = await read('../scripts/backup/run.sh');
  const archive = await read('../scripts/backup/storage_archive.py');
  assert.match(workflow, /db: \[lytmoz, mozlyt\]/);
  assert.match(workflow, /LYTMOZ_STORAGE_SERVICE_ROLE_KEY/);
  assert.match(workflow, /MOZLYT_STORAGE_SERVICE_ROLE_KEY/);
  assert.match(workflow, /ARCHIVE_S3_ENDPOINT/);
  assert.match(run, /storage_archive\.py" archive/);
  assert.match(run, /aws s3 sync/);
  assert.match(run, /head-object/);
  assert.match(archive, /object\/list-v2\//);
  assert.match(archive, /object_count/);
});

test('Storage archive walks nested folders and records integrity metadata', async () => {
  const archive = await read('../scripts/backup/storage_archive.py');
  assert.match(archive, /def walk_bucket/);
  assert.match(archive, /yield from walk_bucket/);
  assert.match(archive, /hashlib\.sha256/);
  assert.match(archive, /content_type/);
  assert.match(archive, /manifest\.json/);
  assert.match(archive, /--cipher-algo", "AES256/);
});

test('Storage restore validates checksums and uses the authenticated Storage API', async () => {
  const archive = await read('../scripts/backup/storage_archive.py');
  assert.match(archive, /def restore/);
  assert.match(archive, /Checksum mismatch/);
  assert.match(archive, /x-upsert/);
  assert.match(archive, /bucket\/"/);
  assert.match(archive, /SUPABASE_SERVICE_ROLE_KEY/);
});

test('preflight blocks missing archive credentials before database operations', async () => {
  const preflight = await read('../scripts/backup/preflight.sh');
  const run = await read('../scripts/backup/run.sh');
  assert.match(run, /bash "\$HERE\/preflight\.sh"/);
  assert.ok(run.indexOf('preflight.sh') < run.indexOf('Counting rows'));
  for (const secret of ['SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'ARCHIVE_S3_ENDPOINT',
    'ARCHIVE_S3_BUCKET', 'AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY']) {
    assert.ok(preflight.includes(secret), 'missing preflight validation for ' + secret);
  }
  assert.doesNotMatch(preflight, /echo\s+["'][^"']*\$(?:DB_URL|SUPABASE_SERVICE_ROLE_KEY|BACKUP_PASSPHRASE)/);
});

test('recovery guide documents independent archive and full Storage restore boundary', async () => {
  const guide = await read('../docs/operations/database-restore.md');
  assert.match(guide, /independent S3-compatible object store/);
  assert.match(guide, /storage_archive\.py restore/);
  assert.match(guide, /service-role key must never be exposed/i);
  assert.match(guide, /full Storage restore has been rehearsed/i);
});

test('App 76 is grounded in the existing encrypted two-project backup workflow', async () => {
  const workflow = await read('../.github/workflows/database-backup.yml');
  const runbook = await read('../docs/operations/database-restore.md');
  assert.match(workflow, /db: \[lytmoz, mozlyt\]/);
  assert.match(workflow, /BACKUP_PASSPHRASE/);
  assert.match(workflow, /retention-days: 30/);
  assert.match(runbook, /Use a new replacement Supabase project/);
  assert.match(runbook, /storage_archive\.py restore/);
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
  assert.doesNotMatch(preflight, /(?:echo|printf)[^\n]*\$(?:DB_URL|SUPABASE_SERVICE_ROLE_KEY|BACKUP_PASSPHRASE)|printenv/);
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
  assert.match(runbook, /restore-prep\.sql before schema\.sql/);
  assert.match(runbook, /Never skip it, and never restore over a live project that still contains required data/);
});
