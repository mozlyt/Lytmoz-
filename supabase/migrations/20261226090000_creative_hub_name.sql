-- App 47 is now called Creative Hub (was AI Studio), as the owner asked on 26 Dec 2026.
-- Only the display name changes: its number, section, rights and data stay the same.
update public.gov_applications
   set name = 'Creative Hub'
 where app_no = 47 and name = 'AI Studio';
