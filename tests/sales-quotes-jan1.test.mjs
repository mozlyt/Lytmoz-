// Sales > Quotes (1 Jan 2027): the screen, the client's page and the database file fit together.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const admin = read('admin.html'), app = read('assets/quotes-app.js'), page = read('quote/index.html'), crm = read('assets/crm-app.js');
const sql = read('supabase/migrations/20270101180000_sales_quotes.sql');

test('Sales has an Orders | Quotes row and loads the quotes code', () => {
  assert.ok(admin.includes('id="sq-root"') && admin.includes('data-go="sl:quotes"') && admin.includes("LZQuotes.open($('sq-root'))"));
  assert.ok(admin.includes('assets/gigs.js?v=1') && admin.includes('assets/quotes-app.js?v=1') && admin.includes('assets/crm-app.js?v=5'));
});
test('the screen only calls the quote functions and never sends anything itself', () => {
  for (const f of ['sq_list', 'sq_save', 'sq_send', 'sq_mark', 'sq_copy']) assert.ok(app.includes("'" + f + "'"), f);
  assert.ok(!/nc_notify|send_email|resend|fetch\(/i.test(app));
  assert.ok(app.includes('https://wa.me/') && app.includes('HQ does not send it'));
});
test('CRM can start a quote from a lead', () => {
  assert.ok(crm.includes('data-crm-quote') && crm.includes('LZQuotes.startFor'));
});
test('the client page checks the link, pays nothing and links the terms', () => {
  assert.ok(page.includes('noindex') && page.includes("/^[0-9a-f]{64}$/") && page.includes("sb.rpc('sq_public'") && page.includes("sb.rpc('sq_public_answer'"));
  assert.ok(page.includes('href=\'/terms/\'') || page.includes("a.href='/terms/'"));
  assert.ok(page.includes('Nothing is paid on this page') && !/innerHTML/.test(page));
});
test('the database keeps quotes closed and only the link functions are open to the public', () => {
  assert.ok(/revoke all on public\.hq_quotes from anon, authenticated/.test(sql) || /revoke all on (table )?public\.hq_quotes/.test(sql));
  assert.ok(/grant execute on function public\.sq_public\(text\), public\.sq_public_answer\(text, boolean, text, text\) to anon, authenticated/.test(sql));
  assert.ok(sql.includes("hq_quote_ok_limit") && sql.includes("'quote_discount'") && sql.includes("rule) values (aid, 1, 'owner')"));
  assert.ok(!/insert into public\.(invoices|payments)/.test(sql), 'accepting makes no invoice or payment');
});
