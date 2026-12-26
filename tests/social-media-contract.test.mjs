import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix+', found '+f.length);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/social-media-app.js'),sql=mig('_app59_social_media.sql');
test('App 59 has a dedicated HQ panel, script, route and permission-gated navigation',()=>{
 assert.match(admin,/\[59, 'Social Media'/);assert.match(admin,/data-panel="socialmedia"/);
 assert.match(admin,/assets\/social-media-app\.js/);assert.match(admin,/LZSocialMedia\.open\(sub\)/);
 assert.match(admin,/content\.view/);
});
test('channel registry is constrained and does not store credentials',()=>{
 assert.match(sql,/platform in \('Facebook','Instagram','LinkedIn','TikTok','YouTube','X','Pinterest','Other'\)/);
 assert.doesNotMatch(sql,/access_token|refresh_token|password|client_secret/i);
});
test('content planning has explicit workflow states and planned dates',()=>{
 assert.match(sql,/status in \('draft','review','approved','scheduled','published','archived'\)/);
 assert.match(sql,/status_='scheduled' and scheduled_for_ is null/);
 assert.match(app,/Nothing goes out until the owner presses Post or Schedule below/);
});
test('direct table access is revoked and event history is append-only',()=>{
 assert.match(sql,/enable row level security/);assert.match(sql,/revoke all on public\.social_media_channels/);
 assert.match(sql,/social_media_events_no_edit/);assert.match(sql,/before update or delete on public\.social_media_events/);
});
test('management RPCs require staff (owner included) and explicit manage permission',()=>{
 assert.match(sql,/content\.manage/);assert.match(sql,/public\.is_staff\(\)/);
});
test('only registered channels can receive planned posts',()=>assert.match(sql,/not exists\(select 1 from public\.social_media_channels where id=channel_id_\)/));

test('Wave 3: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app59_social_media.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
