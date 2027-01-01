// Gig terms page (1 Jan 2027): the 8 terms the owner approved, linked from the gig menu and the order sheet.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');

test('terms page holds the 8 approved terms', () => {
  const t = read('../terms/index.html');
  assert.match(t, /<link rel="canonical" href="https:\/\/lytmoz\.com\/terms\/">/);
  const items = t.match(/<li><strong>/g) || [];
  assert.equal(items.length, 8);
  for (const s of ["stop anytime with 7 days' notice before your next bill", 'Setup fee (GH₵500):', 'charged at the monthly price. After 14 days, no refund.',
    'work pauses 7 days after an unpaid invoice is due; the gig stops after 30 days', 'Website files are handed over once all invoices are paid.',
    'ad spend, SMS, domain and Paystack costs are paid to others', 'start at your next bill.', 'Lytmoz can end a gig with 14 days\' notice and refunds unused paid time.'])
    assert.ok(t.includes(s), s);
});

test('gig menu, order sheet, home footer and sitemap link to the terms', () => {
  const g = read('../gigs/index.html');
  assert.equal((g.match(/href="\/terms\/"/g) || []).length, 2);
  assert.match(read('../index.html'), /<a href="\/terms\/">Gig terms<\/a>/);
  assert.match(read('../sitemap.xml'), /https:\/\/lytmoz\.com\/terms\//);
});
