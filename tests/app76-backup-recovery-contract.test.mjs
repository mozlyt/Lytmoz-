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
  assert.match(archive, /object\\/list-v2\\//);
  assert.match(archive, /object\\/list-v2\\//);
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
