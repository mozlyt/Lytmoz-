-- Alerts for new email and new messages (24 Dec 2026).
-- 1. New email: whoever was given the address it came to gets a bell alert (and a phone alert, if they switched
--    phone alerts on). Mail to an address nobody was given alerts the owner.
-- 2. New message in Messages (one-to-one chat): the other person gets an alert. While an earlier alert from the
--    same person is still unread from the last 10 minutes, no new one is added, so a quick back-and-forth
--    does not flood the bell.
-- Both use nc_notify, which only alerts the owner and active staff, never clients, and never the sender.
-- An alert never stops the email or message from being saved.

create or replace function public.mail_alert_on_in()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare r uuid; who text; title text;
begin
 if new.direction <> 'in' then return null; end if;
 begin
  who := coalesce(nullif(btrim(new.from_name), ''), new.from_addr);
  title := left('New email to ' || new.mailbox, 160);
  for r in
    select m.profile_id from public.hq_mail_alias_members m where new.alias_id is not null and m.alias_id = new.alias_id
    union
    select p.id from public.profiles p where p.role = 'admin'
      and not exists (select 1 from public.hq_mail_alias_members m where new.alias_id is not null and m.alias_id = new.alias_id)
  loop
    perform public.nc_notify(r, title, left('From ' || who || ': ' || coalesce(nullif(btrim(new.subject), ''), '(no subject)'), 300), 'Email & Inbox', 'mail', 'normal');
  end loop;
 exception when others then raise warning 'mail alert not sent for %: %', new.id, sqlerrm;
 end;
 return null;
end $function$;

drop trigger if exists hq_mail_alert on public.hq_mail;
create trigger hq_mail_alert after insert on public.hq_mail for each row execute function public.mail_alert_on_in();

create or replace function public.chat_alert_on_message()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare t public.chat_threads; r uuid; s public.profiles; ttl text;
begin
 begin
  select * into t from public.chat_threads where id = new.thread_id;
  if not found then return null; end if;
  r := case when t.a = new.sender then t.b else t.a end;
  select * into s from public.profiles where id = new.sender;
  ttl := left('Message from ' || coalesce(nullif(btrim(s.name), ''), s.email, 'someone'), 160);
  if not exists (select 1 from public.hq_notifications n where n.recipient_id = r and n.source_app = 'Messages' and n.title = ttl
                   and n.read_at is null and n.archived_at is null and n.created_at > now() - interval '10 minutes') then
    perform public.nc_notify(r, ttl,
      case when nullif(btrim(new.text), '') is null then 'Sent you a file.' else left(new.text, 300) end, 'Messages',
      case when (select p.role from public.profiles p where p.id = r) = 'admin'
           then case when s.role = 'client' then 'chat' else 'staffchat' end end, 'normal');
  end if;
 exception when others then raise warning 'message alert not sent for %: %', new.id, sqlerrm;
 end;
 return null;
end $function$;

drop trigger if exists chat_message_alert on public.chat_messages;
create trigger chat_message_alert after insert on public.chat_messages for each row execute function public.chat_alert_on_message();

revoke all on function public.mail_alert_on_in(), public.chat_alert_on_message() from public, anon, authenticated;
