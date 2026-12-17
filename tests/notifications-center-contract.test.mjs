import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html');
const app=read('../assets/notifications-center-app.js');
const sql=read('../supabase/migrations/20261216003000_app71_notifications_center.sql');

test('App 71 is registered as Notifications Center with its own panel, route and script',()=>{
 assert.match(admin,/\[71, 'Notifications Center', 'bell', \['notifications'\], 'Alerts in one place'\]/);
 assert.ok(admin.includes('data-panel="notifications"'));
 assert.ok(admin.includes('id="nc-root"'));
 assert.ok(admin.includes('data-go="notifications"'));
 assert.ok(admin.includes('assets/notifications-center-app.js'));
 assert.ok(admin.includes("tab === 'notifications' && window.LZNotifications"));
});

test('notifications are recipient-scoped and direct table access is revoked',()=>{
 assert.ok(sql.includes('recipient_id uuid not null references public.profiles(id)'));
 assert.ok(sql.includes('where recipient_id=auth.uid()'));
 assert.ok(sql.includes('enable row level security'));
 assert.ok(sql.includes('from public,anon,authenticated'));
});

test('only the owner or active staff with management permission can publish organization announcements',()=>{
 assert.ok(sql.includes("not public.is_staff() or not(public.is_admin() or public.has_permission('notifications.manage'))"));
 assert.ok(!sql.includes("public.ap_active_staff(auth.uid())"), 'the owner must not be locked out (release audit B1)');
 assert.ok(sql.includes("public.has_permission('notifications.manage')"));
 assert.ok(sql.includes('public.ap_active_staff(pr.id)'));
 assert.ok(sql.includes('function public.nc_publish('));
});

test('read and archive actions are restricted to the signed-in recipient',()=>{
 assert.ok(sql.includes('function public.nc_mark_read('));
 assert.ok(sql.includes('function public.nc_archive('));
 assert.ok(sql.includes('recipient_id=auth.uid()'));
 assert.ok(sql.includes('before update or delete on public.hq_notification_events'));
});

test('notification validation constrains content, category, priority and source metadata',()=>{
 for(const v of ['announcement','operations','system','security','normal','high','urgent','char_length(trim(coalesce(title_']) assert.ok(sql.includes(v));
});

test('UI supports inbox filters, read/archive actions and manager announcements without external-delivery claims',()=>{
 for(const v of ['nc_context','nc_mark_read','nc_archive','nc_publish','Unread','Archived','Publish to staff']) assert.ok(app.includes(v));
 assert.ok(app.includes('does not send email, SMS or push messages'));
 assert.ok(!/\b(prompt|alert|confirm)\s*\(/.test(app));
});
