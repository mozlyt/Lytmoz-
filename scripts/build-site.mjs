// Builds the folder Cloudflare publishes as lytmoz.com.
// It copies only the files visitors need, so the repository's code, database
// files, tests and notes are not served on the website.
// Run: node scripts/build-site.mjs   (writes ./_site)
import { cpSync, rmSync, mkdirSync, readdirSync, statSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT = join(ROOT, '_site');

// Top-level names that never go on the website.
export const PRIVATE_TOP = new Set([
  '.git', '.github', '.wrangler', 'node_modules', '_site', '__pycache__',
  'docs', 'supabase', 'tests', 'scripts',
  'README.md', 'package.json', 'package-lock.json', 'wrangler.jsonc',
  '.gitignore', '.nojekyll', 'CNAME', '.assetsignore', '.dev.vars', '.env',
]);
const MAX_FILE = 25 * 1024 * 1024; // Cloudflare's limit for one file

export function isPublic(rel) {
  const parts = rel.split('/');
  if (PRIVATE_TOP.has(parts[0])) return false;
  if (parts.some((p) => p === '__pycache__' || p === '.DS_Store' || p === 'tests')) return false; // test files stay off the site
  if (rel.endsWith('.md')) return false; // notes, not pages
  return true;
}

function build() {
  rmSync(OUT, { recursive: true, force: true });
  mkdirSync(OUT);
  let files = 0;
  for (const name of readdirSync(ROOT)) {
    if (!isPublic(name)) continue;
    cpSync(join(ROOT, name), join(OUT, name), {
      recursive: true,
      filter: (src) => {
        const rel = src.slice(ROOT.length + 1).split('\\').join('/');
        if (!isPublic(rel)) return false;
        const s = statSync(src);
        if (s.isFile()) {
          if (s.size > MAX_FILE) throw new Error(rel + ' is over 25 MB, which Cloudflare will not publish');
          files++;
        }
        return true;
      },
    });
  }
  if (files > 20000) throw new Error(files + ' files: over Cloudflare\'s 20,000 file limit');
  splitInlineScripts();
  console.log('Built _site with ' + files + ' files');
}

// Faster HQ on phones (26 Dec 2026): a page's big inline script (HQ's main code is about 500 KB) is written to its own
// file named after its contents, so the phone keeps it and only downloads it again when it changes. The page itself
// is then small and quick to check for updates. The code in the repository stays where it is.
export const SPLIT_MIN = 20 * 1024;
export function splitHtml(html, page, write) {
  return html.replace(/<script>([\s\S]*?)<\/script>/g, (all, code) => {
    if (code.length < SPLIT_MIN) return all;
    const name = page.replace(/\.html$/, '') + '-' + createHash('sha256').update(code).digest('hex').slice(0, 12) + '.js';
    write(name, code);
    return '<script src="/assets/page/' + name + '"></script>';
  });
}
function splitInlineScripts() {
  mkdirSync(join(OUT, 'assets', 'page'), { recursive: true });
  for (const page of readdirSync(OUT).filter((n) => n.endsWith('.html'))) {
    const file = join(OUT, page), html = readFileSync(file, 'utf8');
    const out = splitHtml(html, page, (name, code) => writeFileSync(join(OUT, 'assets', 'page', name), code));
    if (out !== html) writeFileSync(file, out);
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) build();
