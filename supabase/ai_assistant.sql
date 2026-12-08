-- AI assistant chat inside HQ for the owner and staff.
-- Conversations are not stored in the database (they stay on the person's device); only usage (tokens, cost)
-- is logged so the owner can see spending. Who may use it: the owner, plus every active staff member when
-- ai_settings.chat_for = 'everyone', or only positions with the 'ai.chat' permission when it is 'permission'.

insert into public.org_permissions (key, description) values ('ai.chat', 'Use the AI assistant')
on conflict (key) do update set description = excluded.description;

alter table public.ai_settings add column if not exists chat_for text not null default 'everyone' check (chat_for in ('everyone', 'permission', 'owner'));
alter table public.ai_usage add column if not exists kind text not null default 'build' check (kind in ('build', 'chat'));

create or replace function public.ai_access()
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'owner', public.is_admin(),
    'generate', public.has_permission('ai.generate'),
    'chat', public.is_admin() or (public.is_staff() and exists (select 1 from public.ai_settings s where s.id = 1 and
              (s.chat_for = 'everyone' or (s.chat_for = 'permission' and public.has_permission('ai.chat'))))),
    'builds', (select count(*) from public.ai_builds b where public.is_admin() or public.has_permission('ai.generate') or b.created_by = (select auth.uid())
               or (b.work_item_id is not null and public.can_see_work(b.work_item_id))),
    'ai_ready', (select json_agg(provider) from public.integrations where provider in ('anthropic', 'openai') and secret_id is not null),
    'month_cents', case when public.is_admin() then (select coalesce(sum(cost_cents), 0) from public.ai_usage where created_at >= date_trunc('month', now())) end);
$$;
revoke all on function public.ai_access() from public, anon;
grant execute on function public.ai_access() to authenticated;
