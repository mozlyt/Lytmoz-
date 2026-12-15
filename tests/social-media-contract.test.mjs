import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/social-media-app.js'),sql=read('../supabase/migrations/20261215150000_app59_social_media.sql');
test('App 59 has a dedicated HQ panel, script, route and permission-gated navigation',()=>{
 assert.match(admin,/\[59, 'Social Media'/);assert.match(admin,/data-panel="socialmedia"/);
 assert.match(admin,/assets\/social-media-app\.js/);assert.match(admin,/LZSocialMedia\.open\(sub\)/);
 assert.match(admin,/socialmedia\.view/);
});
test('channel registry is constrained and does not store credentials',()=>{
 assert.match(sql,/platform in \('Facebook','Instagram','LinkedIn','TikTok','YouTube','X','Pinterest','Other'\)/);
 assert.doesNotMatch(sql,/access_token|refresh_token|password|client_secret/i);
});
test('content planning has explicit workflow states and planned dates',()=>{
 assert.match(sql,/status in \('draft','review','approved','scheduled','published','archived'\)/);
 assert.match(sql,/status_='scheduled' and scheduled_for_ is null/);
 assert.match(app,/No post is published or scheduled on a social network from HQ/);
});
test('direct table access is revoked and event history is append-only',()=>{
 assert.match(sql,/enable row level security/);assert.match(sql,/revoke all on public\.social_media_channels/);
 assert.match(sql,/social_media_events_no_edit/);assert.match(sql,/before update or delete on public\.social_media_events/);
});
test('management RPCs require active staff and explicit manage permission',()=>{
 assert.match(sql,/socialmedia\.manage/);assert.match(sql,/public\.ap_active_staff/);
});
test('only registered channels can receive planned posts',()=>assert.match(sql,/not exists\(select 1 from public\.social_media_channels where id=channel_id_\)/));
