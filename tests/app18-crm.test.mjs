import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { Script } from 'node:vm';

const here = dirname(fileURLToPath(import.meta.url));
const read = (p) => readFileSync(join(here, '..', p), 'utf8');
const ui = read('assets/crm-app.js');
import { readdirSync } from 'node:fs';
const sql = read('supabase/migrations/' + readdirSync(join(here, '..', 'supabase/migrations')).filter((n) => n.endsWith('_app18_crm.sql'))[0]);
const hq = read('admin.html');

test('CRM browser module parses as valid JavaScript', () => {
  assert.doesNotThrow(() => new Script(ui));
});

test('App 18 exposes the agreed sales playbook stages', () => {
  for (const stage of ['new_prospect','contacted','engaged','qualified','proposal_requested','proposal_sent','won','lost','nurture']) {
    assert.match(ui, new RegExp(stage));
    assert.match(sql, new RegExp(stage));
  }
});

test('CRM interface uses database-owned list, update, notes and history functions', () => {
  for (const fn of ['crm_leads_list','crm_lead_update','crm_lead_note','crm_lead_notes']) {
    assert.ok(ui.includes(fn), `missing RPC call: ${fn}`);
    assert.ok(sql.includes(`function public.${fn}`), `missing database function: ${fn}`);
  }
});

test('CRM SQL requires owner or explicit consultations permission', () => {
  assert.match(sql, /public\.is_admin\(\) or public\.has_permission\('consultations\.manage'\)/);
  assert.match(sql, /revoke all on function public\.crm_leads_list/);
  assert.match(sql, /grant execute on function public\.crm_leads_list[^;]* to authenticated/);
  assert.match(sql, /alter table public\.crm_lead_details enable row level security/);
  assert.match(sql, /alter table public\.crm_lead_activities enable row level security/);
});

test('HQ mounts the CRM app in the existing Leads workspace', () => {
  assert.ok(hq.includes('assets/crm-app.js?v=5'));
  assert.ok(hq.includes("if (window.LZCRM) LZCRM.open('leads');"));
  assert.ok(hq.includes('CRM · Leads &amp; pipeline'));
  assert.ok(hq.includes("LZCRM.open('crm-staff-root')"));
  assert.ok(!hq.includes("sb.from('leads').select('*').order('id', { ascending: false }).limit(200)"));
});

test('lead editor and activity note forms are wired to submit handlers', () => {
  assert.match(ui, /<form class="crm-edit" data-crm-save=/);
  assert.match(ui, /<form class="crm-note" data-crm-note=/);
  assert.match(ui, /f\.matches\('\[data-crm-save\]'\)/);
  assert.match(ui, /f\.matches\('\[data-crm-note\]'\)/);
});

test('Wave 3: the public form is never blocked, assignment notifies, and follow-ups reach My Day', () => {
  assert.match(sql, /exception when others then raise warning 'CRM seed skipped/);
  assert.match(sql, /exception when others then raise warning 'CRM stage sync skipped/);
  assert.match(sql, /has_permission_for\(assigned_to_, 'consultations\.manage'\)/);
  assert.match(sql, /nc_notify\(assigned_to_, 'Lead assigned to you'/);
  assert.match(sql, /'Lead follow-up'/);
  assert.ok(ui.includes("rpc('crm_team')"));
  assert.ok(ui.includes('<select id="crm-stage" aria-label="Pipeline stage">'));
});
