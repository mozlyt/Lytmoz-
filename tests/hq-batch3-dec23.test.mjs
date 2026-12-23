// Batch 3 of the 23 Dec 2026 duplicates-and-gaps fixes: one client inbox, staff posts and automation in one place, one source for staff details.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

const portal = fs.readFileSync(new URL('../portal.html', import.meta.url), 'utf8');
const admin = fs.readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
const sql = fs.readFileSync(new URL('../supabase/migrations/20261223080000_hq_batch3_staff_details_one_source.sql', import.meta.url), 'utf8');

test('clients have one Messages tab, with the support team at the top', () => {
  assert.doesNotMatch(portal, /data-view="support"/);
  assert.doesNotMatch(portal, /data-v="support"/);
  const chat = portal.slice(portal.indexOf('<section data-v="chat"'), portal.indexOf('<div id="chat-root"></div>'));
  assert.match(chat, /id="messages-card"/);
  assert.match(chat, /Lytmoz support team/);
  assert.match(portal, /if \(view === 'support'\) view = 'chat';/, 'old links to Support still land somewhere');
  assert.match(portal, /n = unread\.chat \+ unread\.support/, 'one badge counts both');
});

test('Forum sits in Discuss & Channels, Marketing Automation inside Workflow Automation', () => {
  assert.match(admin, /\[25, 'Forum topics', 'chat', \['forum'\], '[^']*', null, 40\]/);
  assert.match(admin, /\[60, 'Marketing Automation', 'flow', \['marketingautomation'\], '[^']*', null, 72\]/);
});

test('job title and manager are copied both ways, and the one-time fill only fills empty fields', () => {
  assert.match(sql, /after update of title, reports_to on public\.staff/);
  assert.match(sql, /after update of job_title, manager_profile_id on public\.employee_records/);
  assert.equal((sql.match(/pg_trigger_depth\(\) > 1/g) || []).length, 2);
  assert.match(sql, /coalesce\(e\.job_title, /);
  assert.match(sql, /coalesce\(e\.manager_profile_id, s\.reports_to\)/);
  assert.doesNotMatch(sql, /\b(delete|truncate|drop table|alter table|grant|revoke)\b/i);
});
