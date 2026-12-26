-- Readiness check, Dec 26: two small tidy-ups from the Supabase security advisor (HQ database "lytmoz").
-- 1. hr_details_to_staff and staff_details_to_hr are trigger functions. Postgres never lets anyone call a
--    trigger function directly, so this changes nothing in practice; it only stops the advisor listing them.
--    The triggers keep working, because a trigger runs as the table's owner, not as the caller.
revoke execute on function public.hr_details_to_staff() from public, anon, authenticated;
revoke execute on function public.staff_details_to_hr() from public, anon, authenticated;
