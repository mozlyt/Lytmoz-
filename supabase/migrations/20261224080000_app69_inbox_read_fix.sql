-- App 69 Email & Inbox: the Inbox could not list mail (24 Dec 2026).
-- The hq_mail read rule looked up hq_mail_alias_members directly, but signed-in people may not read that table,
-- so every list of mail failed with "permission denied for table hq_mail_alias_members".
-- The rule now asks a checked function instead. Who sees what stays the same.

create or replace function public.mail_alias_member(alias_id_ bigint)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select alias_id_ is not null and exists (select 1 from public.hq_mail_alias_members m
   where m.alias_id = alias_id_ and m.profile_id = (select auth.uid()));
$function$;
revoke all on function public.mail_alias_member(bigint) from public, anon;
grant execute on function public.mail_alias_member(bigint) to authenticated;

drop policy if exists hq_mail_read on public.hq_mail;
create policy hq_mail_read on public.hq_mail for select to authenticated using (
  public.mail_can('read') or (direction = 'out' and sent_by = (select auth.uid()))
  or (alias_id is not null and public.mail_alias_member(alias_id)));
