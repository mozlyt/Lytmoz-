import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html');
const app=read('../assets/meetings-video-app.js');
const sql=read('../supabase/migrations/20261216002000_app70_meetings_video.sql');

test('App 70 is registered in the approved Communication & Knowledge catalogue',()=>{
 assert.match(admin, /\[70, 'Meetings & Video', 'live', \['meetings'\], 'Video meetings'\]/);
 assert.ok(admin.includes('data-panel="meetings"'));
 assert.ok(admin.includes('id="mv-root"'));
 assert.ok(admin.includes('data-go="meetings"'));
 assert.ok(admin.includes('assets/meetings-video-app.js'));
 assert.ok(admin.includes("tab === 'meetings' && window.LZMeetings"));
});

test('meeting data has separate records for meetings, attendees, actions and append-only events',()=>{
 for(const t of ['hq_meetings','hq_meeting_attendees','hq_meeting_actions','hq_meeting_events']) assert.ok(sql.includes('create table public.'+t));
 assert.ok(sql.includes('before update or delete on public.hq_meeting_events'));
});

test('meeting creation validates date order, required title and HTTPS-only links',()=>{
 assert.ok(sql.includes('ends_at>starts_at'));
 assert.ok(sql.includes("char_length(trim(coalesce(title_,''))) not between 2 and 180"));
 assert.ok(sql.includes("meeting_url_ !~ '^https://'"));
});

test('meeting and action workflows are protected by active-staff and permission checks',()=>{
 assert.ok(sql.includes("'meetings.view'"));
 assert.ok(sql.includes("'meetings.manage'"));
 assert.ok(sql.includes('public.ap_active_staff(auth.uid())'));
 assert.ok(sql.includes('public.has_permission(\'meetings.manage\')'));
});

test('meeting records capture agenda, minutes, decisions, attendees and follow-up actions',()=>{
 for(const field of ['agenda text','minutes text','decisions text','attendee_name text','attendee_email text','due_on date','status text']) assert.ok(sql.includes(field));
 for(const fn of ['mv_context','mv_meeting_create','mv_meeting_update','mv_attendee_add','mv_action_create','mv_action_update']) assert.ok(sql.includes('function public.'+fn+'('));
});

test('the UI exposes meeting creation, attendee capture, meeting records and action tracking',()=>{
 for(const s of ['mv_meeting_create','mv_meeting_update','mv_attendee_add','mv_action_create','mv_action_update','Meeting minutes','Meetings & Video']) assert.ok(app.includes(s));
 assert.ok(app.includes('HTTPS'));
 assert.ok(!/\b(prompt|alert|confirm)\s*\(/.test(app));
});

test('video provider and invitation delivery are not represented as connected capabilities',()=>{
 assert.ok(app.includes('does not host video calls'));
 assert.ok(app.includes('does not'));
});
