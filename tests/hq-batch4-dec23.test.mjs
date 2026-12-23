// HQ batch 4 (23 Dec 2026): public blog, public survey and event links, owner-alone steps,
// prototype facts form and calendar extras.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261223090000_hq_batch4_public_links_calendar_owner_alone.sql');

test('owner may finish production and hand-ins alone, and it is logged', () => {
  for (const [fn, key] of [['mf_confirm', 'production.confirm'], ['pos_handin_add', 'pos.manage'], ['pos_saving_add', 'pos.manage']]) {
    const body = sql.split('create or replace function public.' + fn + '(')[1].split('end $function$;')[0];
    assert.ok(body.includes("public.hq_owner_alone('" + key + "')"), fn);
    assert.ok(body.includes("gov_log('approval.owner_self'"), fn);
  }
});

test('public functions open to visitors; staff functions stay closed to them', () => {
  for (const f of ['blog_public_list()', 'blog_public_get(text)', 'pub_form_get(text,text)', 'pub_survey_answer(text,text,text,jsonb,smallint,text)', 'pub_event_signup(text,text,text,text)'])
    assert.ok(sql.includes('grant execute on function public.' + f + ' to anon, authenticated;'), f);
  for (const f of ['share_links()', 'ai_build_facts(bigint,jsonb)', 'cal_extra(timestamptz,timestamptz)']) {
    assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon;'), f);
    assert.ok(sql.includes('grant execute on function public.' + f + ' to authenticated;'), f);
  }
  assert.match(sql, /where status='published' and slug is not null/);
  assert.match(sql, /p.status='published' and p.slug=/);
});

test('public answers and sign-ups are limited and checked', () => {
  assert.match(sql, /share_key=key_ and status='active'/);
  assert.match(sql, /status='published' and ends_at>now\(\)/);
  assert.match(sql, />= 200 then raise exception 'Too many answers/);
  assert.match(sql, />= 200 then raise exception 'Too many sign-ups/);
  assert.match(sql, /Keep only answers to this survey's own questions/);
  assert.match(sql, /Already signed up/);
});

test('prototype facts are escaped and only change finished, unapproved prototypes', () => {
  const body = sql.split('create or replace function public.ai_build_facts(')[1].split('end $function$;')[0];
  assert.match(body, /b.status <> 'ready'/);
  assert.match(body, /'&','&amp;'/);
  assert.match(body, /'<','&lt;'/);
  const studio = read('assets/studio.js');
  assert.ok(studio.includes("id=\"ai-facts\""));
  assert.ok(studio.includes("sb.rpc('ai_build_facts'"));
});

test('calendar shows site jobs and approved leave, read only', () => {
  assert.match(sql, /l.status='approved'/);
  assert.match(sql, /j.lead = me or exists\(select 1 from public.field_job_crew/);
  const cal = read('apps/calendar/calendar-app.js');
  assert.ok(cal.includes("sb.rpc('cal_extra'"));
  assert.ok(cal.includes('Managed in Field Service'));
  assert.ok(cal.includes('All day · Approved leave'));
  assert.ok(read('admin.html').includes('apps/calendar/calendar-app.js?v=4'));
});

test('public pages exist and build text safely', () => {
  const blog = read('blog/index.html'), form = read('f/index.html');
  assert.ok(blog.includes("sb.rpc('blog_public_list')") && blog.includes("sb.rpc('blog_public_get'"));
  assert.ok(form.includes("sb.rpc('pub_survey_answer'") && form.includes("sb.rpc('pub_event_signup'"));
  for (const page of [blog, form]) assert.ok(!page.includes('innerHTML'), 'no innerHTML on public pages');
  assert.ok(form.includes('name="robots" content="noindex"'));
  assert.ok(read('robots.txt').includes('Disallow: /f/'));
  assert.ok(read('sitemap.xml').includes('https://lytmoz.com/blog/'));
  assert.ok(read('index.html').includes('href="/blog/"'));
});

test('staff apps offer the public links', () => {
  assert.ok(read('assets/surveys-feedback-app.js').includes('Copy public link'));
  assert.ok(read('assets/events-app.js').includes('Copy sign-up link'));
  const admin = read('admin.html');
  assert.ok(admin.includes('assets/surveys-feedback-app.js?v=2') && admin.includes('assets/events-app.js?v=2') && admin.includes('assets/blog-app.js?v=2'));
});
