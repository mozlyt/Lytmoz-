-- Email & Inbox (app 69), 26 Dec 2026: conversations, Open / Waiting / Done, and "Take it".
-- 1. Conversations: an email and every reply to it are one row in the Inbox. A reply sent from HQ joins the email it
--    answers. A new email joins the conversation with the same customer, at the same company address, with the same
--    subject (Re:, Fwd: and the like left out) that was active in the last 90 days.
-- 2. Status: a customer's email makes the conversation Open (it reopens a Done one); a reply from HQ makes it Waiting;
--    staff mark it Done. Open comes first in the Inbox.
-- 3. Take it: one person says they are handling a conversation, so two people do not answer the same customer.
--    Replying takes it when nobody has it. "Mine" shows a person's own conversations.
-- Who sees a conversation is who sees its mail: the owner and staff with the email inbox right see all; a person given
-- an address sees that address's conversations.

create table public.hq_mail_convs (
  id bigint generated always as identity primary key,
  mailbox text not null check (char_length(mailbox) between 3 and 254),
  alias_id bigint references public.hq_mail_aliases(id) on delete set null,
  party text not null default '' check (char_length(party) <= 254),
  party_name text check (party_name is null or char_length(party_name) <= 200),
  subject text not null default '' check (char_length(subject) <= 300),
  subject_key text not null default '' check (char_length(subject_key) <= 300),
  status text not null default 'open' check (status in ('open','waiting','done')),
  assigned_to uuid references public.profiles(id) on delete set null,
  assigned_at timestamptz,
  msgs int not null default 0,
  unread int not null default 0,
  last_at timestamptz not null default now(),
  last_dir text check (last_dir in ('in','out')),
  last_preview text not null default '' check (char_length(last_preview) <= 200),
  done_at timestamptz,
  created_at timestamptz not null default now()
);
create index hq_mail_convs_find_idx on public.hq_mail_convs(lower(mailbox), party, subject_key, last_at desc);
create index hq_mail_convs_list_idx on public.hq_mail_convs(status, last_at desc);
create index hq_mail_convs_alias_idx on public.hq_mail_convs(alias_id);
create index hq_mail_convs_who_idx on public.hq_mail_convs(assigned_to);
alter table public.hq_mail_convs enable row level security;
revoke all on public.hq_mail_convs from anon, authenticated;

alter table public.hq_mail add column conv_id bigint references public.hq_mail_convs(id) on delete set null;
create index hq_mail_conv_idx on public.hq_mail(conv_id, created_at);

-- The subject without Re:, Fwd: and the like, in lower case, so replies find their conversation.
create or replace function public.mail_subject_key(s text)
 returns text language sql immutable set search_path to '' as $function$
 select left(btrim(regexp_replace(lower(regexp_replace(coalesce(s,''), '^(\s*(re|fw|fwd|aw|sv|vs|wg|tr|rif|antw)\s*(\[\d+\])?\s*:\s*)+', '', 'i')), '\s+', ' ', 'g')), 300);
$function$;

-- Who may see a conversation: everyone's inbox (email inbox right, or the owner) or the people given its address.
create or replace function public.mail_conv_ok(alias_ bigint)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select public.mail_can('read') or (alias_ is not null and exists (
   select 1 from public.hq_mail_alias_members m where m.alias_id = alias_ and m.profile_id = (select auth.uid())));
$function$;

-- Before a mail is stored: find its conversation, or start one.
create or replace function public.mail_conv_link()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare cid bigint; pty text; k text := public.mail_subject_key(new.subject);
begin
 if new.conv_id is not null then return new; end if;
 if new.in_reply_to is not null then select conv_id into cid from public.hq_mail where id = new.in_reply_to; end if;
 pty := lower(coalesce(case when new.direction = 'in' then new.from_addr else new.to_addrs[1] end, ''));
 if cid is null then
  select c.id into cid from public.hq_mail_convs c
   where lower(c.mailbox) = lower(new.mailbox) and c.party = pty and c.subject_key = k and c.last_at > now() - interval '90 days'
   order by c.last_at desc limit 1;
 end if;
 if cid is null then
  insert into public.hq_mail_convs(mailbox, alias_id, party, party_name, subject, subject_key, status, last_at, created_at)
  values (left(new.mailbox,254), new.alias_id, left(pty,254), case when new.direction = 'in' then left(new.from_name,200) end,
    left(coalesce(new.subject,''),300), k, case when new.direction = 'in' then 'open' else 'waiting' end, new.created_at, new.created_at)
  returning id into cid;
 end if;
 new.conv_id := cid;
 return new;
end $function$;

-- After a mail is stored: the conversation's latest mail, counts and status. Replying takes it when nobody has it.
create or replace function public.mail_conv_after()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
 if new.conv_id is null then return new; end if;
 update public.hq_mail_convs c set
   msgs = c.msgs + 1,
   unread = c.unread + case when new.direction = 'in' and not new.is_read then 1 else 0 end,
   last_at = greatest(c.last_at, new.created_at), last_dir = new.direction,
   last_preview = left(btrim(regexp_replace(coalesce(nullif(new.body_text,''), new.subject, ''), '\s+', ' ', 'g')), 200),
   party_name = coalesce(c.party_name, case when new.direction = 'in' and lower(new.from_addr) = c.party then left(new.from_name,200) end),
   alias_id = coalesce(c.alias_id, new.alias_id),
   status = case when new.direction = 'in' then 'open' else 'waiting' end,
   done_at = case when new.direction = 'in' then null else c.done_at end,
   assigned_to = case when new.direction = 'out' and c.assigned_to is null then new.sent_by else c.assigned_to end,
   assigned_at = case when new.direction = 'out' and c.assigned_to is null and new.sent_by is not null then now() else c.assigned_at end
  where c.id = new.conv_id;
 return new;
end $function$;

-- Read / unread and a mail moving to another address keep the conversation in step.
create or replace function public.mail_conv_sync()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
 if new.conv_id is null then return new; end if;
 if new.is_read is distinct from old.is_read then
  update public.hq_mail_convs c set unread = (select count(*) from public.hq_mail m where m.conv_id = c.id and m.direction = 'in' and not m.is_read) where c.id = new.conv_id;
 end if;
 if new.alias_id is distinct from old.alias_id and new.alias_id is not null then
  update public.hq_mail_convs c set alias_id = new.alias_id, mailbox = left(new.mailbox,254) where c.id = new.conv_id and (c.alias_id is null or c.alias_id = old.alias_id);
 end if;
 return new;
end $function$;

create trigger hq_mail_conv_link before insert on public.hq_mail for each row execute function public.mail_conv_link();
create trigger hq_mail_conv_after after insert on public.hq_mail for each row execute function public.mail_conv_after();
create trigger hq_mail_conv_sync after update of is_read, alias_id on public.hq_mail for each row execute function public.mail_conv_sync();

-- Mail already in HQ joins conversations, oldest first.
do $$
declare m record; cid bigint; pty text; k text;
begin
 for m in select * from public.hq_mail where conv_id is null order by created_at, id loop
  cid := null; k := public.mail_subject_key(m.subject);
  pty := lower(coalesce(case when m.direction = 'in' then m.from_addr else m.to_addrs[1] end, ''));
  if m.in_reply_to is not null then select conv_id into cid from public.hq_mail where id = m.in_reply_to; end if;
  if cid is null then
   select c.id into cid from public.hq_mail_convs c where lower(c.mailbox) = lower(m.mailbox) and c.party = pty and c.subject_key = k order by c.last_at desc limit 1;
  end if;
  if cid is null then
   insert into public.hq_mail_convs(mailbox, alias_id, party, party_name, subject, subject_key, last_at, created_at)
   values (left(m.mailbox,254), m.alias_id, left(pty,254), case when m.direction = 'in' then left(m.from_name,200) end, left(coalesce(m.subject,''),300), k, m.created_at, m.created_at)
   returning id into cid;
  end if;
  update public.hq_mail set conv_id = cid where id = m.id;
  update public.hq_mail_convs set last_at = greatest(last_at, m.created_at), alias_id = coalesce(alias_id, m.alias_id),
    party_name = coalesce(party_name, case when m.direction = 'in' then left(m.from_name,200) end) where id = cid;
 end loop;
 update public.hq_mail_convs c set
   msgs = s.n, unread = s.unread, last_dir = s.last_dir, last_preview = s.preview,
   -- Mail filed away before (archived) counts as Done; otherwise the last word decides.
   status = case when s.ins > 0 and s.ins = s.archived_ins then 'done' when s.last_dir = 'in' then 'open' else 'waiting' end,
   done_at = case when s.ins > 0 and s.ins = s.archived_ins then s.last_at end
  from (select conv_id, count(*) n, count(*) filter (where direction='in' and not is_read) unread,
          count(*) filter (where direction='in') ins, count(*) filter (where direction='in' and archived) archived_ins, max(created_at) last_at,
          (array_agg(direction order by created_at desc, id desc))[1] last_dir,
          left(btrim(regexp_replace(coalesce((array_agg(coalesce(nullif(body_text,''), subject, '') order by created_at desc, id desc))[1], ''), '\s+', ' ', 'g')), 200) preview
        from public.hq_mail where conv_id is not null group by conv_id) s
  where s.conv_id = c.id;
end $$;

-- The Inbox list. show_: open, waiting, done, or mine (the person's own, not Done). alias_: an address id, 'other' for
-- mail to addresses that are not set up, or null for every address the person may see.
create or replace function public.mail_convs(show_ text default 'open', alias_ text default null, limit_ int default 60)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); rd boolean := public.mail_can('read'); a bigint;
begin
 if not public.is_staff() then raise exception 'You cannot read the inbox.' using errcode='42501'; end if;
 if coalesce(show_,'') not in ('open','waiting','done','mine') then raise exception 'Choose Open, Waiting, Done or Mine.'; end if;
 if alias_ is not null and alias_ <> 'other' then
  if alias_ !~ '^[0-9]{1,18}$' then raise exception 'Unknown address.'; end if;
  a := alias_::bigint;
 end if;
 return coalesce((select jsonb_agg(to_jsonb(x) - 'o' order by x.o, x.last_at desc) from (
   select c.id, c.mailbox, c.alias_id, c.party, c.party_name, c.subject, c.status, c.msgs, c.unread, c.last_at, c.last_dir, c.last_preview,
     c.assigned_to is not null as taken, coalesce(c.assigned_to = me, false) as mine,
     (select coalesce(nullif(p.name,''), split_part(p.email,'@',1)) from public.profiles p where p.id = c.assigned_to) as assigned_name,
     case c.status when 'open' then 0 when 'waiting' then 1 else 2 end as o
   from public.hq_mail_convs c
   where (rd or (c.alias_id is not null and exists (select 1 from public.hq_mail_alias_members m where m.alias_id = c.alias_id and m.profile_id = me)))
     and case when show_ = 'mine' then c.assigned_to = me and c.status <> 'done' else c.status = show_ end
     and (alias_ is null or (alias_ = 'other' and c.alias_id is null) or c.alias_id = a)
   order by o, c.last_at desc
   limit least(greatest(coalesce(limit_,60),1),200)) x), '[]'::jsonb);
end $function$;

-- Counts for the Inbox tabs, for the same addresses as the list.
create or replace function public.mail_conv_counts(alias_ text default null)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); rd boolean := public.mail_can('read'); a bigint;
begin
 if not public.is_staff() then return jsonb_build_object('open',0,'waiting',0,'mine',0,'unread',0); end if;
 if alias_ is not null and alias_ <> 'other' then
  if alias_ !~ '^[0-9]{1,18}$' then raise exception 'Unknown address.'; end if;
  a := alias_::bigint;
 end if;
 return (select jsonb_build_object(
   'open', count(*) filter (where c.status = 'open'),
   'waiting', count(*) filter (where c.status = 'waiting'),
   'mine', count(*) filter (where c.assigned_to = me and c.status <> 'done'),
   'unread', count(*) filter (where c.unread > 0 and c.status <> 'done'))
  from public.hq_mail_convs c
  where (rd or (c.alias_id is not null and exists (select 1 from public.hq_mail_alias_members m where m.alias_id = c.alias_id and m.profile_id = me)))
    and (alias_ is null or (alias_ = 'other' and c.alias_id is null) or c.alias_id = a));
end $function$;

-- One conversation: its details for the reader. The mails themselves are read from hq_mail (conv_id), as before.
create or replace function public.mail_conv(id_ bigint)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare c public.hq_mail_convs; me uuid := auth.uid();
begin
 select * into c from public.hq_mail_convs where id = id_;
 if not found or not public.is_staff() or not public.mail_conv_ok(c.alias_id) then raise exception 'That conversation is not in your inbox.' using errcode='42501'; end if;
 return jsonb_build_object('id', c.id, 'mailbox', c.mailbox, 'alias_id', c.alias_id, 'party', c.party, 'party_name', c.party_name, 'subject', c.subject,
   'status', c.status, 'msgs', c.msgs, 'unread', c.unread, 'last_at', c.last_at, 'taken', c.assigned_to is not null, 'mine', coalesce(c.assigned_to = me, false),
   'assigned_name', (select coalesce(nullif(p.name,''), split_part(p.email,'@',1)) from public.profiles p where p.id = c.assigned_to), 'assigned_at', c.assigned_at);
end $function$;

-- Open, Waiting or Done, and read / unread for the whole conversation.
create or replace function public.mail_conv_set(id_ bigint, status_ text default null, read_ boolean default null)
 returns void language plpgsql security definer set search_path to '' as $function$
declare c public.hq_mail_convs;
begin
 select * into c from public.hq_mail_convs where id = id_ for update;
 if not found or not public.is_staff() or not public.mail_conv_ok(c.alias_id) then raise exception 'That conversation is not in your inbox.' using errcode='42501'; end if;
 if status_ is not null and status_ not in ('open','waiting','done') then raise exception 'Choose Open, Waiting or Done.'; end if;
 if status_ is not null and status_ <> c.status then
  update public.hq_mail_convs set status = status_, done_at = case when status_ = 'done' then now() end where id = id_;
 end if;
 if read_ is not null then
  update public.hq_mail set is_read = read_ where conv_id = id_ and direction = 'in' and is_read <> read_
   and (read_ or id = (select max(id) from public.hq_mail where conv_id = id_ and direction = 'in'));
 end if;
end $function$;

-- Take it (I am handling it), take over from someone else, or leave it for others.
create or replace function public.mail_conv_take(id_ bigint, take_ boolean default true)
 returns void language plpgsql security definer set search_path to '' as $function$
declare c public.hq_mail_convs; me uuid := auth.uid();
begin
 select * into c from public.hq_mail_convs where id = id_ for update;
 if not found or not public.is_staff() or not public.mail_conv_ok(c.alias_id) then raise exception 'That conversation is not in your inbox.' using errcode='42501'; end if;
 if coalesce(take_, true) then
  update public.hq_mail_convs set assigned_to = me, assigned_at = now() where id = id_;
 else
  if c.assigned_to is distinct from me and not public.mail_can('read') then raise exception 'Only the person handling it can leave it.'; end if;
  update public.hq_mail_convs set assigned_to = null, assigned_at = null where id = id_;
 end if;
end $function$;

revoke all on function public.mail_subject_key(text), public.mail_conv_ok(bigint), public.mail_conv_link(), public.mail_conv_after(), public.mail_conv_sync(),
  public.mail_convs(text,text,int), public.mail_conv_counts(text), public.mail_conv(bigint), public.mail_conv_set(bigint,text,boolean), public.mail_conv_take(bigint,boolean) from public, anon;
revoke all on function public.mail_conv_link(), public.mail_conv_after(), public.mail_conv_sync(), public.mail_conv_ok(bigint) from authenticated;
grant execute on function public.mail_convs(text,text,int), public.mail_conv_counts(text), public.mail_conv(bigint), public.mail_conv_set(bigint,text,boolean),
  public.mail_conv_take(bigint,boolean) to authenticated;
