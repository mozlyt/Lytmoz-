-- Client HQ Inbox: email (27 Dec 2026). The portal's Messages tab becomes an Inbox with Support, Direct messages and Email.
-- 1. client_mail_send(): a client writes an email inside Client HQ. It is stored as an email received at
--    support@<main domain> (or the main domain's default address if support@ is not set up), from the client's own
--    confirmed sign-in address, so it lands in HQ > Email & Inbox as a conversation, exactly as if the client had sent it
--    from their own email app. Staff answer from HQ as usual, and the answer goes to the client's real inbox. A reply
--    from the client's own inbox joins the same conversation. This function sends nothing outside HQ.
-- 2. Email received from a client's address on a Lytmoz (main domain) address is linked to that client.
-- 3. A new conversation with a client is given ("Take it") to the client's account manager, who gets an alert.
--    Who may open a conversation in HQ is unchanged (Email & Inbox right, or the people given its address).
-- 4. client_mail_list(): the client's own email conversations with Lytmoz, read-only, only mail to or from the client's
--    confirmed address on the main domain. Email for other HQ domains (MOZLYT) never shows in Client HQ.

-- The signed-in person's confirmed email address, in lower case (null when not confirmed).
create or replace function public.client_mail_addr()
 returns text language sql stable security definer set search_path to '' as $function$
 select lower(u.email) from auth.users u where u.id = (select auth.uid()) and u.email_confirmed_at is not null;
$function$;

-- Where Client HQ email goes: support@ on the main domain, else that domain's default address, else its first address.
create or replace function public.client_mail_box()
 returns table(addr text, alias_id bigint, name text) language sql stable security definer set search_path to '' as $function$
 select x.addr, x.alias_id, x.name from (
  select a.local_part || '@' || a.domain as addr, a.id as alias_id, a.display_name as name,
    case when a.local_part = 'support' then 0 when a.is_default then 1 else 2 end as o, a.id
  from public.hq_mail_aliases a join public.hq_mail_domains d on d.domain = a.domain and d.is_main
  union all
  select 'support@' || public.mail_domain(), null::bigint, 'Lytmoz support team', 9, 0
 ) x order by x.o, x.id limit 1;
$function$;

-- A client writes an email in Client HQ (a new one, or a reply in one of their conversations).
create or replace function public.client_mail_send(subject_ text, body_ text, conv_ bigint default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare me uuid := auth.uid(); addr text := public.client_mail_addr(); nm text; b record; c public.hq_mail_convs;
  subj text := btrim(coalesce(subject_, '')); txt text := btrim(coalesce(body_, '')); prev bigint; mid bigint; cid bigint;
  dom text := public.mail_domain();
begin
 if me is null or not public.is_client(me) then raise exception 'Only client accounts can email Lytmoz from Client HQ.' using errcode = '42501'; end if;
 if addr is null then raise exception 'Confirm your email address first, then try again.' using errcode = '22023'; end if;
 if char_length(txt) < 1 then raise exception 'Write your message first.' using errcode = '22023'; end if;
 if char_length(txt) > 20000 then raise exception 'Your message is too long. Keep it under 20,000 characters.' using errcode = '22023'; end if;
 if char_length(subj) > 200 then raise exception 'Keep the subject under 200 characters.' using errcode = '22023'; end if;
 if (select count(*) from public.hq_mail m where m.client_id = me and m.provider_id like 'clienthq:%' and m.created_at > now() - interval '1 day') >= 30 then
  raise exception 'You have sent 30 emails today. Please use Support or WhatsApp until tomorrow.' using errcode = '54000';
 end if;
 select coalesce(nullif(btrim(p.name), ''), split_part(addr, '@', 1)) into nm from public.profiles p where p.id = me;
 if conv_ is not null then
  select * into c from public.hq_mail_convs where id = conv_;
  if not found or c.party <> addr or split_part(lower(c.mailbox), '@', 2) <> dom then
   raise exception 'That email conversation is not yours.' using errcode = '42501';
  end if;
  select max(m.id) into prev from public.hq_mail m where m.conv_id = c.id;
  subj := case when c.subject ~* '^\s*re\s*:' then c.subject else left('Re: ' || coalesce(nullif(c.subject, ''), 'Your message'), 300) end;
  insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, subject, body_text, provider_id, status, client_id, alias_id, conv_id, in_reply_to)
  values ('in', c.mailbox, addr, left(nm, 200), array[c.mailbox], subj, txt, 'clienthq:' || gen_random_uuid(), 'received', me, c.alias_id, c.id, prev)
  returning id, conv_id into mid, cid;
  return jsonb_build_object('id', mid, 'conv_id', cid, 'to', c.mailbox);
 end if;
 select * into b from public.client_mail_box();
 insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, subject, body_text, provider_id, status, client_id, alias_id)
 values ('in', b.addr, addr, left(nm, 200), array[b.addr], coalesce(nullif(subj, ''), 'Message from Client HQ'), txt, 'clienthq:' || gen_random_uuid(), 'received', me, b.alias_id)
 returning id, conv_id into mid, cid;
 return jsonb_build_object('id', mid, 'conv_id', cid, 'to', b.addr);
end $function$;

-- The client's email with Lytmoz: their conversations on the main domain, newest first, with each email's text.
create or replace function public.client_mail_list()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); addr text := public.client_mail_addr(); dom text := public.mail_domain(); b record;
begin
 if me is null or not public.is_client(me) then raise exception 'Only client accounts have Client HQ email.' using errcode = '42501'; end if;
 select * into b from public.client_mail_box();
 return jsonb_build_object('address', addr, 'to', b.addr, 'to_name', b.name, 'convs', case when addr is null then '[]'::jsonb else coalesce((
  select jsonb_agg(x.j order by x.last_at desc) from (
   select c.last_at, jsonb_build_object('id', c.id, 'subject', c.subject, 'mailbox', c.mailbox, 'status', c.status, 'last_at', c.last_at,
     'last_dir', c.last_dir, 'preview', c.last_preview, 'with', coalesce(a.display_name, 'Lytmoz'),
     'mails', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'dir', m.direction, 'subject', m.subject, 'text', left(m.body_text, 20000),
         'at', m.created_at, 'via', case when m.provider_id like 'clienthq:%' then 'hq' else 'email' end) order by m.created_at, m.id)
       from public.hq_mail m where m.conv_id = c.id and m.status in ('received', 'sent')
         and ((m.direction = 'in' and lower(m.from_addr) = addr) or (m.direction = 'out' and addr = any (select lower(t) from unnest(m.to_addrs) t)))), '[]'::jsonb)) as j
   from public.hq_mail_convs c left join public.hq_mail_aliases a on a.id = c.alias_id
   where c.party = addr and split_part(lower(c.mailbox), '@', 2) = dom
     and exists (select 1 from public.hq_mail m where m.conv_id = c.id and m.status in ('received', 'sent'))
   order by c.last_at desc limit 30) x), '[]'::jsonb) end);
end $function$;

-- Email from a client's address to a Lytmoz address is linked to the client (only when one client has that address).
create or replace function public.mail_client_link()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare who uuid[];
begin
 if new.direction <> 'in' or new.client_id is not null then return new; end if;
 if split_part(lower(new.mailbox), '@', 2) <> public.mail_domain() then return new; end if;
 select array_agg(p.id) into who from public.profiles p where lower(p.email) = lower(new.from_addr) and p.role = 'client';
 if array_length(who, 1) = 1 and public.is_client(who[1]) then new.client_id := who[1]; end if;
 return new;
exception when others then
 raise warning 'client link skipped for %: %', new.from_addr, sqlerrm; return new;
end $function$;

-- A client's new conversation goes to their account manager ("Take it"), who gets an alert unless the normal email
-- alert already reaches them (they are given that address, or they are an admin and nobody is given it).
create or replace function public.mail_client_route()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare mgr uuid; nm text; got boolean;
begin
 if new.direction <> 'in' or new.client_id is null or new.conv_id is null then return null; end if;
 select m.manager_id into mgr from public.client_account_managers m where m.client_id = new.client_id and public.contact_eligible(m.manager_id) limit 1;
 if mgr is null then return null; end if;
 update public.hq_mail_convs set assigned_to = mgr, assigned_at = now() where id = new.conv_id and assigned_to is null;
 got := found;
 if got and not exists (select 1 from public.hq_mail_alias_members am where new.alias_id is not null and am.alias_id = new.alias_id and am.profile_id = mgr)
    and not (exists (select 1 from public.profiles p where p.id = mgr and p.role = 'admin')
             and not exists (select 1 from public.hq_mail_alias_members am where new.alias_id is not null and am.alias_id = new.alias_id)) then
  select coalesce(nullif(btrim(p.name), ''), new.from_addr) into nm from public.profiles p where p.id = new.client_id;
  perform public.nc_notify(mgr, left('Email from your client ' || coalesce(nm, new.from_addr), 160),
    left(coalesce(nullif(btrim(new.subject), ''), '(no subject)') || ' · in Email & Inbox, Mine', 300), 'Email & Inbox', 'mail', 'normal');
 end if;
 return null;
exception when others then
 raise warning 'client email routing skipped for %: %', new.id, sqlerrm; return null;
end $function$;

drop trigger if exists hq_mail_client_link on public.hq_mail;
drop trigger if exists hq_mail_zz_client_route on public.hq_mail;
-- Before-insert triggers run by name: hq_mail_alias_fill (address) -> hq_mail_client_link -> hq_mail_conv_link.
create trigger hq_mail_client_link before insert on public.hq_mail for each row execute function public.mail_client_link();
-- After hq_mail_conv_after, so the conversation exists and replies from HQ keep their own Take it rule.
create trigger hq_mail_zz_client_route after insert on public.hq_mail for each row execute function public.mail_client_route();

revoke all on function public.client_mail_addr(), public.client_mail_box(), public.client_mail_send(text, text, bigint), public.client_mail_list(),
  public.mail_client_link(), public.mail_client_route() from public, anon, authenticated;
grant execute on function public.client_mail_send(text, text, bigint), public.client_mail_list() to authenticated;
