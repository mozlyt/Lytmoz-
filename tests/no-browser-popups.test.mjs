// HQ requirement (claude/hq-dialog-standard.md): no browser alert(), confirm() or prompt() anywhere in the site.
// Every pop-up goes through the shared Lytmoz system (assets/lz-ui.js), which every HQ page loads before its apps.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = new URL('..', import.meta.url).pathname;
const SKIP = new Set(['node_modules', 'tests', 'supabase', '.git', 'docs']);
function files(dir, out = []) {
  for (const n of readdirSync(dir)) {
    if (SKIP.has(n)) continue;
    const p = join(dir, n), s = statSync(p);
    if (s.isDirectory()) files(p, out); else if (/\.(html|js|mjs)$/.test(n)) out.push(p);
  }
  return out;
}
// strip comments so a sentence like "never use alert()" in a comment does not count
const code = (t) => t.replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|[^:'"\\])\/\/[^\n]*/g, '$1');

test('no browser alert(), confirm() or prompt() anywhere in the site', () => {
  const found = [];
  for (const f of files(ROOT)) {
    const t = code(readFileSync(f, 'utf8'));
    const re = /(^|[^.\w$])(alert|confirm|prompt)\s*\(|window\.(alert|confirm|prompt)\s*\(/g;
    let m; while ((m = re.exec(t))) found.push(f.replace(ROOT, '') + ': ' + t.slice(m.index, m.index + 60).trim());
  }
  assert.deepEqual(found, [], 'Use LZ.ui (assets/lz-ui.js) instead:\n' + found.join('\n'));
});

test('HQ pages load the shared dialog system before their apps', () => {
  for (const page of ['admin.html', 'portal.html']) {
    const t = readFileSync(join(ROOT, page), 'utf8');
    const ui = t.indexOf('assets/lz-ui.js'), api = t.indexOf('assets/api.js'), chat = t.indexOf('assets/chat.js');
    assert.ok(ui > 0, page + ' loads assets/lz-ui.js');
    assert.ok(api > 0 && api < ui && ui < chat, page + ': lz-ui.js comes after api.js and before the app scripts');
    const firstApp = t.search(/assets\/[a-z-]+-app\.js|assets\/(owner|studio|assistant|governance|timeoff)\.js/);
    assert.ok(firstApp < 0 || ui < firstApp, page + ': lz-ui.js comes before every app script');
  }
});

test('every script that opens a dialog names its app', () => {
  const dir = join(ROOT, 'assets');
  for (const n of readdirSync(dir).filter((x) => x.endsWith('.js') && x !== 'lz-ui.js')) {
    const t = readFileSync(join(dir, n), 'utf8');
    const uses = /\bUI[a-z]*\.(confirm|ask|tell)\(|LZ\.ui\.for\(/.test(t);
    if (uses) assert.match(t, /LZ\.ui\.for\('[^']+', '[a-z-]+'\)/, n + ' gives its dialogs an app name and icon');
  }
});

test('every dropdown opens the Lytmoz picker, not the phone or browser list', () => {
  const ui = readFileSync(join(ROOT, 'assets/lz-ui.js'), 'utf8');
  for (const ev of ['pointerdown', 'mousedown', 'click', 'keydown'])
    assert.match(ui, new RegExp("doc\\.addEventListener\\('" + ev + "'[^\\n]*closest\\('select'\\)|doc\\.addEventListener\\('" + ev + "', function \\(e\\) \\{ var s = target\\(e\\)|doc\\.addEventListener\\('" + ev + "', function \\(e\\) \\{ if \\(e\\.pointerType"), 'lz-ui.js intercepts ' + ev + ' on dropdowns');
  assert.match(ui, /LZ\.ui\.pick = pick/, 'lz-ui.js exposes the picker');
  const out = [];
  for (const f of files(ROOT)) {
    const t = code(readFileSync(f, 'utf8'));
    if (/<select[^>]*\bdata-native\b/.test(t) || /setAttribute\(\s*['"]data-native['"]/.test(t)) out.push(f.replace(ROOT, ''));
  }
  assert.deepEqual(out, [], 'Dropdowns must not opt out of the Lytmoz picker:\n' + out.join('\n'));
});

test('database backups stay encrypted and restore-tested (Governance Code F5.2, F5.3)', () => {
  const wf = readFileSync(join(ROOT, '.github/workflows/database-backup.yml'), 'utf8');
  const run = readFileSync(join(ROOT, 'scripts/backup/run.sh'), 'utf8');
  const upload = wf.slice(wf.indexOf('actions/upload-artifact'));
  assert.match(upload, /\*\.gpg/, 'only the encrypted file is uploaded');
  assert.doesNotMatch(upload, /\.sql|\.tar\.gz\s*$|\/\*\s*$/m, 'no plain dump (.sql, .tar.gz or a whole folder) is uploaded');
  assert.doesNotMatch(wf, /git-auto-commit|git push|git commit/, 'backups are never committed to this public repository');
  assert.match(run, /--symmetric --cipher-algo AES256/, 'backups are encrypted with AES-256');
  assert.match(run, /restore-prep\.sql -f \/tmp\/restore\/schema\.sql/, 'the restore test runs restore-prep.sql before schema.sql');
  assert.match(run, /compare\.py/, 'the restored copy is compared with live');
});
