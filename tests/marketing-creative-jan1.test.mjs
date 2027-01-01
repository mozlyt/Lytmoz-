// Marketing & Creative fixes (1 Jan 2027, owner's yes to all six). Source checks; the database checks are in
// tests/db/marketing-creative (run.sh, on a throw-away local database).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const admin = read('admin.html'), css = read('assets/app.css'), rows = read('assets/lz-scrollrow.js');
const sql = read('supabase/migrations/20270101120000_marketing_creative_fixes.sql');

test('1. tabs and filters in the Marketing & Creative apps sit in one sideways row', () => {
  assert.match(css, /\.mk-xrow\{display:flex;gap:6px;flex-wrap:nowrap;overflow-x:auto/);
  assert.match(css, /\.mk-xrow>\*\{flex:none;white-space:nowrap\}/);
  assert.match(rows, /\.mk-xrow,/, 'the rows get the arrows at their ends');
  for (const [f, label] of [['blog-app.js', 'Show articles'], ['events-app.js', 'Events'], ['surveys-feedback-app.js', 'Surveys'], ['social-media-app.js', 'Social Media'],
    ['ads-app.js', 'Ad campaigns'], ['email-marketing-app.js', 'Show campaigns'], ['email-marketing-app.js', 'Show company'], ['websites-app.js', 'Change stage']]) {
    assert.ok(read('assets/' + f).includes('mk-xrow lz-scrollrow" role="toolbar" aria-label="' + label + '"'), f + ': ' + label);
  }
  assert.doesNotMatch(read('assets/events-app.js'), /function nav\(\)\{return '<div class="row" style="gap:8px;flex-wrap:wrap">/);
});

test('1. a long list of email lists becomes a dropdown', () => {
  const app = read('assets/email-marketing-app.js');
  assert.match(app, /lists\.length > 5 \? '<label style="max-width:360px">Show list<select data-em-listpick>/);
  assert.match(app, /hasAttribute\('data-em-listpick'\)\) \{ S\.list = t\.value; paint\(\); \}/);
});

test('2. Email Marketing can put one approved Design Studio picture at the top of a campaign', () => {
  const app = read('assets/email-marketing-app.js');
  assert.match(app, /rpc\('email_picture_choices'\)\.catch/, 'the app still opens if the pictures cannot load');
  assert.match(app, /<select name="design" data-em-pic>/);
  assert.match(app, /rpc\('email_marketing_campaign_picture', \{ campaign_id_: id, design_id_: want \}\)/);
  assert.match(app, /design_: design \|\| null/, 'the preview shows the picture');
  assert.match(app, /createSignedUrl\(path, 3600\)/, 'HQ shows the private picture through a short link');
  assert.match(sql, /kind = 'design' and status = 'approved' and binned_at is null/);
  assert.match(sql, /raise exception 'Choose a design that has been approved in Design Studio\.'/);
  assert.match(sql, /content_at = now\(\)/, 'a new picture needs a new test before sending');
  assert.match(sql, /case when pic is not null then '<!--LZPIC-->' else '' end \|\| public\.em_body_html/);
  const lib = read('supabase/functions/campaign-send/campaign.ts'), fn = read('supabase/functions/campaign-send/index.ts');
  assert.match(lib, /export const PIC = "<!--LZPIC-->"/);
  assert.match(lib, /\/\^https:\\\/\\\/\[\^\\s"'<>\]\+\$\/\.test\(url\)/, 'only an https link becomes a picture');
  assert.match(lib, /const html = withPicture\(/);
  assert.match(fn, /const items = await addPictures\(/);
  assert.match(fn, /const \[tt\] = await addPictures\(\[\{ \.\.\.t \}\]\)/, 'the test email has the picture too');
  assert.match(fn, /createSignedUrl\(p, PIC_SECONDS\)/);
});

test('3. a 1 or 2 star survey answer alerts the owner and Surveys managers', () => {
  assert.match(sql, /if new\.rating is null or new\.rating > 2 then return new; end if;/);
  assert.match(sql, /has_permission_for\(st\.profile_id, 'surveys\.manage'\)/);
  assert.match(sql, /'Surveys & Feedback', 'surveys', 'high'\);/);
  assert.match(sql, /create trigger sf_low_score_alert after insert on public\.hq_survey_responses/);
});

test('4. a publisher can give a blog article a day to go out', () => {
  const app = read('assets/blog-app.js');
  assert.match(app, /data-bl-when>'\+\(dayOf\(p\)\?'Change the day':'Publish on a day'\)/);
  assert.match(app, /rpc\('blog_post_schedule',\{id_:q\.id,at_:at\.toISOString\(\)\}\)/);
  assert.match(sql, /if not public\.blog_can\('publish'\) then raise exception 'Only a publisher can set a publish date\.'/);
  assert.match(sql, /perform cron\.schedule\('blog-publish', '\*\/10 \* \* \* \*', 'select public\.blog_tick\(\)'\)/);
  assert.match(sql, /public\.has_permission_for\(p\.publish_set_by, 'blog\.publish'\)/, 'only while whoever set the day may still publish');
});

test('5. the public event sign-up has a "keep me posted" box that needs an email', () => {
  const f = read('f/index.html');
  assert.match(f, /Keep me posted by email about news and other events\. I can unsubscribe at any time\./);
  assert.match(f, /if\(v\.keep\)a\.keep_posted_=true;/, 'the tick is sent only when it is ticked');
  assert.match(sql, /'Enter your email so we can keep you posted\.'/);
  assert.match(sql, /someone who stopped emails, bounced or complained is left exactly as they are/);
  assert.match(sql, /grant execute on function public\.pub_event_signup\(text, text, text, text, boolean\) to anon, authenticated;/);
});

test('6. website prototypes live in Website Builder only', () => {
  assert.doesNotMatch(admin, /\['studio', 'sites', 'Website prototypes'/);
  assert.match(admin, /\[22, 'Website Builder', 'web', \['wb', 'studio', 'sites', 'set:web'\]/);
  assert.match(read('assets/websites-app.js'), /data-go="studio">See all<\/button>/);
});

test('the changed screens load fresh copies', () => {
  for (const v of ['app.css?v=93', 'lz-scrollrow.js?v=2', 'email-marketing-app.js?v=4', 'social-media-app.js?v=6', 'events-app.js?v=3', 'surveys-feedback-app.js?v=3',
    'ads-app.js?v=2', 'websites-app.js?v=10', 'blog-app.js?v=3']) assert.ok(admin.includes('assets/' + v), v);
});
