-- Readiness check, Dec 26: small tidy-ups for the MOZLYT database ("mozlyt"), run there, not in HQ.
-- 1. Trigger functions can't be called directly, so revoking EXECUTE changes nothing for the site;
--    it only stops the advisor listing them as callable by visitors.
revoke execute on function public.tg_link_franchise_country() from public, anon, authenticated;
revoke execute on function public.tg_link_franchise_order() from public, anon, authenticated;
-- 2. Pin the search path of two small time helpers (the advisor's "mutable search_path" warning).
--    in_window uses no tables, and slot_ok already calls public.in_window by its full name.
alter function public.in_window(time, time, time) set search_path = '';
alter function public.slot_ok(text, time, time) set search_path = '';
