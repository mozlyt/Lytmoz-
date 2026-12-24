// Alerts for new email and new messages (24 Dec 2026): bell and phone alerts through nc_notify.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const sql = fs.readFileSync(new URL('../supabase/migrations/20261224110000_mail_chat_alerts.sql', import.meta.url), 'utf8');

test('new email alerts the people given that address, or the owner when nobody has it', () => {
  assert.match(sql, /create trigger hq_mail_alert after insert on public\.hq_mail for each row execute function public\.mail_alert_on_in\(\)/);
  assert.ok(sql.includes("if new.direction <> 'in' then return null; end if;"));
  assert.ok(sql.includes("select p.id from public.profiles p where p.role = 'admin'"));
  assert.ok(sql.includes("'Email & Inbox', 'mail', 'normal'"));
});

test('a new message alerts the other person, without flooding the bell', () => {
  assert.match(sql, /create trigger chat_message_alert after insert on public\.chat_messages for each row execute function public\.chat_alert_on_message\(\)/);
  assert.ok(sql.includes("r := case when t.a = new.sender then t.b else t.a end;"));
  assert.ok(sql.includes("n.read_at is null and n.archived_at is null and n.created_at > now() - interval '10 minutes'"));
});

test('an alert never stops the email or message from being saved', () => {
  assert.equal((sql.match(/exception when others then raise warning/g) || []).length, 2);
  assert.equal((sql.match(/security definer set search_path to ''/g) || []).length, 2);
});
