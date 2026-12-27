-- Staff inboxes (27 Dec 2026).
-- 1. Anyone who works at Lytmoz can be given an email address, even when their sign-in is also used as a client
--    account. Before, only sign-ins marked "staff" were listed and accepted, so a staff member whose sign-in is also a
--    client (for example the HR Officer) could not be ticked under hr@ in Email & Inbox.
-- 2. A position's starter pack inboxes reach people who were already in the position before the pack was set.
--    The owner gives them from the Position Catalogue; nothing is given by itself.
begin;

-- Works at Lytmoz: the owner, or an active staff member.
create or replace function public.mail_person_ok(person uuid)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select exists (select 1 from public.profiles p where p.id = person and p.role = 'admin')
     or exists (select 1 from public.staff s where s.profile_id = person and s.status = 'active');
$function$;

-- People the owner can tick under an address: everyone who works at Lytmoz, with their position.
create or replace function public.mail_staff()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
 if not public.mail_can('aliases') then raise exception 'You cannot manage email addresses.' using errcode='42501'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), p.email),
     'job', (select string_agg(po.title, ', ' order by po.title) from public.position_assignments pa join public.positions po on po.id = pa.position_id
             where pa.profile_id = p.id and (pa.ends_on is null or pa.ends_on >= current_date)))
   order by coalesce(nullif(p.name,''), p.email))
   from public.profiles p where public.mail_person_ok(p.id)), '[]'::jsonb);
end $function$;

-- Same as before, except who can be given an address (see 1 above).
create or replace function public.mail_alias_save(id_ bigint, local_ text, name_ text, default_ boolean, members_ uuid[], domain_ text DEFAULT NULL::text)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare l text := lower(btrim(coalesce(local_,''))); n text := btrim(coalesce(name_,'')); d text := lower(btrim(coalesce(domain_,'')));
  rid bigint; old public.hq_mail_aliases; who uuid;
begin
 if not public.mail_can('aliases') then raise exception 'You cannot manage email addresses.' using errcode='42501'; end if;
 if position('@' in l) > 0 and d = '' then d := split_part(l, '@', 2); end if;
 l := split_part(l, '@', 1);
 if l !~ '^[a-z0-9]([a-z0-9._-]{0,62}[a-z0-9])?$' then raise exception 'Use letters, numbers, dots, dashes or underscores, like support or sales.team.'; end if;
 if l in ('postmaster','abuse','mailer-daemon','noreply','no-reply') then raise exception '% is kept for email systems. Choose another name.', l; end if;
 if char_length(n) not between 1 and 80 or n ~ '[<>"\r\n]' then raise exception 'Give the sender name, like Lytmoz Support.'; end if;
 if cardinality(coalesce(members_,'{}')) > 50 then raise exception 'Choose up to 50 people.'; end if;
 foreach who in array coalesce(members_,'{}') loop
  if not public.mail_person_ok(who) then raise exception 'Only people who work at Lytmoz can be given an address.'; end if;
 end loop;
 if id_ is not null then
  select * into old from public.hq_mail_aliases where id = id_ for update;
  if not found then raise exception 'That address no longer exists.'; end if;
  if d = '' then d := old.domain; end if;
 end if;
 if d = '' then select domain into d from public.hq_mail_domains where is_main; end if;
 if not exists (select 1 from public.hq_mail_domains where domain = d) then raise exception 'HQ does not hold @% email. Choose one of HQ''s domains.', d; end if;
 if id_ is null then
  if (select count(*) from public.hq_mail_aliases) >= 100 then raise exception 'HQ can hold up to 100 addresses.'; end if;
  if exists (select 1 from public.hq_mail_aliases where local_part = l and domain = d) then raise exception '%@% already exists.', l, d; end if;
  if coalesce(default_,false) then update public.hq_mail_aliases set is_default = false, updated_at = now() where is_default; end if;
  insert into public.hq_mail_aliases(local_part, domain, display_name, is_default, created_by) values (l, d, n, coalesce(default_,false) or not exists (select 1 from public.hq_mail_aliases), auth.uid()) returning id into rid;
  update public.hq_mail set alias_id = rid where alias_id is null and lower(split_part(mailbox,'@',1)) = l and lower(split_part(mailbox,'@',2)) = d;
 else
  if exists (select 1 from public.hq_mail_aliases where local_part = l and domain = d and id <> id_) then raise exception '%@% already exists.', l, d; end if;
  if coalesce(default_,false) and not old.is_default then update public.hq_mail_aliases set is_default = false, updated_at = now() where is_default; end if;
  if old.is_default and not coalesce(default_,false) then raise exception 'Make another address the default first.'; end if;
  update public.hq_mail_aliases set local_part = l, domain = d, display_name = n, is_default = coalesce(default_,false), updated_at = now() where id = id_;
  rid := id_;
 end if;
 delete from public.hq_mail_alias_members where alias_id = rid and not (profile_id = any(coalesce(members_,'{}')));
 insert into public.hq_mail_alias_members(alias_id, profile_id) select rid, x from unnest(coalesce(members_,'{}')) x on conflict do nothing;
 perform public.gov_log('email.alias_saved','allowed','info',null,jsonb_build_object('app_no',69,'alias_id',rid),
   case when old.id is null then null else jsonb_build_object('address',old.local_part || '@' || old.domain,'name',old.display_name) end,
   jsonb_build_object('address',l || '@' || d,'name',n,'default',coalesce(default_,false),'members',cardinality(coalesce(members_,'{}'))), l || '@' || d);
 return rid;
end $function$;

-- The starter pack inboxes that people already in a position do not have yet. give_ = false only lists them;
-- give_ = true gives them. Owner only.
create or replace function public.pos_pack_inboxes(pos_ bigint, give_ boolean default false)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare p public.positions; out_ jsonb; n int := 0;
begin
 if not public.is_admin() then raise exception 'Only the owner gives inboxes.' using errcode='42501'; end if;
 select * into p from public.positions where id = pos_;
 if not found then raise exception 'That position no longer exists.'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id', x.pid, 'name', x.name, 'addresses', x.addrs) order by x.name), '[]'::jsonb) into out_ from (
   select h.profile_id pid, coalesce(nullif(pr.name,''), pr.email) name,
          jsonb_agg(a.local_part || '@' || a.domain order by a.local_part, a.domain) addrs
     from (select distinct pa.profile_id from public.position_assignments pa
            where pa.position_id = p.id and (pa.ends_on is null or pa.ends_on >= current_date)) h
     join public.profiles pr on pr.id = h.profile_id
     join public.hq_mail_aliases a on a.id = any(p.pack_addresses)
    where public.mail_person_ok(h.profile_id)
      and not exists (select 1 from public.hq_mail_alias_members m where m.alias_id = a.id and m.profile_id = h.profile_id)
    group by h.profile_id, pr.name, pr.email) x;
 if give_ and jsonb_array_length(out_) > 0 then
  insert into public.hq_mail_alias_members(alias_id, profile_id)
   select a.id, pa.profile_id from public.position_assignments pa join public.hq_mail_aliases a on a.id = any(p.pack_addresses)
    where pa.position_id = p.id and (pa.ends_on is null or pa.ends_on >= current_date) and public.mail_person_ok(pa.profile_id)
   on conflict do nothing;
  get diagnostics n = row_count;
  perform public.gov_log('email.pack_inboxes_given','allowed','info',null,jsonb_build_object('app_no',69,'position_id',p.id),
    null, jsonb_build_object('position',p.title,'people',out_,'given',n), p.title);
 end if;
 return jsonb_build_object('position', p.title, 'people', out_, 'given', n);
end $function$;

revoke all on function public.mail_person_ok(uuid), public.mail_staff(), public.pos_pack_inboxes(bigint, boolean),
  public.mail_alias_save(bigint,text,text,boolean,uuid[],text) from public, anon;
grant execute on function public.mail_person_ok(uuid), public.mail_staff(), public.pos_pack_inboxes(bigint, boolean),
  public.mail_alias_save(bigint,text,text,boolean,uuid[],text) to authenticated;

commit;
