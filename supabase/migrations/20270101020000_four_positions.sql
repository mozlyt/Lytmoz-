-- Four new positions, 1 Jan 2027 (the owner's pictured chart): Inventory Manager, Marketing Lead, Sales Team Lead and
-- Director of Product. Each gets a summary, duties, what it delivers, hiring requirements, a starter pack, a daily
-- routine, targets (KPIs), Position apps and the position above it, so "Pass it up" goes to the right person.
-- 1. Inventory Manager (level 4, under the COO): stock, buying for the owner's yes, and deliveries.
-- 2. Marketing Lead (level 4, Business Development, Marketing team, under the Head of BizDev): posts, customer emails
--    and client ad results. Posting, campaign sending and ad money stay the owner's, as before.
-- 3. Sales Team Lead (level 4, Business Development, Sales team, under the Head of BizDev): consultations, gig and
--    MOZLYT orders, follow-ups and renewals.
-- 4. Director of Product (level 2, under the CEO): the gig and service catalogue, product versions (PLM), client sites
--    and change requests.
-- Nothing here pays, hires, invites or gives a sensitive right. Sensitive rights (purchase approval, company figures,
-- ad money) are never given by a Position apps tick, so they stay with the owner, given by hand.
-- Pay ranges, who holds each position, team leaders and reporting lines of existing positions are left as they are.
-- Safe to run twice: each part adds only what is missing, found by position code.

begin;

-- ---------- 1. the positions ----------
insert into public.positions (code, title, level, department_id, team_id, reports_to_position_id, summary, responsibilities,
                              deliverables, requirements, blocks, pack_rules, pack_addresses, pack_equipment)
select v.code, v.title, v.level,
       (select d.id from public.departments d where d.name = v.dept),
       (select t.id from public.teams t where t.name = v.team and t.department_id = (select d.id from public.departments d where d.name = v.dept)),
       (select up.id from public.positions up where up.code = v.up),
       v.summary, v.duties, v.delivers, v.req, v.blocks,
       coalesce((select p.pack_rules from public.positions p where p.code = v.peer), '{}'),
       coalesce((select p.pack_addresses from public.positions p where p.code = v.peer), '{}'),
       v.equip
  from (values
  ('inventory_manager', 'Inventory Manager', 4, null, null, 'coo',
   'Keeps stock counted, reordered on time and delivered to customers and franchises.',
   E'Keeps stock levels right in Inventory and flags items running low\nPrepares purchase orders for the owner''s yes in Purchase\nPlans and tracks deliveries and riders in Shipping & Delivery\nCounts stock every week and explains any difference\nKeeps MOZLYT and franchise stock orders moving with Sales',
   E'Weekly stock count\nReorder list before stock runs out\nDeliveries on time',
   E'Has kept stock records or run a store, warehouse or shop\nCareful with counts and numbers\nPlans deliveries and works with riders and suppliers\nUses a phone or laptop for spreadsheets and apps',
   '{duties,work,requests,dept}'::text[], 'operations_officer', E'Laptop\nCompany phone\nStaff ID card'),
  ('marketing_lead', 'Marketing Lead', 4, 'Business Development', 'Marketing', 'bizdev_head',
   'Leads marketing: plans the posts, customer emails and client ads, and guides the Marketing Officer.',
   E'Plans each week''s posts, emails and campaigns with the Marketing Officer\nChecks posts and pictures before the owner posts them\nPrepares customer emails for the owner to send\nRecords client ad budgets and weekly results in Ads Spend\nReports what brought in enquiries each week',
   E'Weekly marketing plan\nMonthly campaign report\nClient ad results every week',
   E'Has run social media pages and paid ads for a business\nWrites clear posts, emails and short scripts\nReads campaign results and explains them simply\nCan guide and check another person''s work',
   '{duties,work,consult,dept}'::text[], 'marketing_officer', E'Laptop\nCompany phone\nStaff ID card'),
  ('sales_team_lead', 'Sales Team Lead', 4, 'Business Development', 'Sales', 'bizdev_head',
   'Leads sales: makes sure every enquiry and order is answered fast and guides the Sales Representatives.',
   E'Makes sure new consultations and gig orders are answered within a day\nChecks the Sales Representatives'' follow-ups and helps with stuck leads\nKeeps MOZLYT and franchise orders moving\nWatches subscriptions that renew this week\nSends the weekly sales note to the Head of Business Development',
   E'Consultations answered within 1 day\nMonthly clients won\nWeekly sales note',
   E'Has sold services or products and closed deals\nFollows up without being reminded\nExplains prices and gig levels clearly\nCan guide and check another person''s work',
   '{duties,consult,clients,work,dept}'::text[], 'sales_rep', E'Laptop\nCompany phone\nStaff ID card'),
  ('product_director', 'Director of Product', 2, null, null, 'ceo',
   'Owns what Lytmoz sells: the gig and service catalogue, product versions and the quality of client sites.',
   E'Keeps the gig and service catalogue clear and up to date, for the owner''s yes\nPlans product versions and changes in Product Lifecycle (PLM)\nReads change requests and decides what goes into the next version\nChecks client sites in Developer Hub and Website Builder\nSends the weekly product note to the CEO',
   E'Up-to-date gig catalogue\nProduct version plan\nChange requests answered within 5 days',
   E'Has planned or managed a website, app or digital product\nUnderstands websites, hosting and online shops\nTurns client requests into clear work for developers\nWrites simple product descriptions and plans',
   '{duties,work,requests,sites,clients,dept}'::text[], 'project_manager', E'Laptop\nStaff ID card')
  ) v(code, title, level, dept, team, up, summary, duties, delivers, req, blocks, peer, equip)
 where not exists (select 1 from public.positions x where x.code = v.code);

-- ---------- 2. daily routines ----------
create temporary table _r (code text, part text, days smallint[], sort int, title text, hint text, app text, counter text) on commit drop;
insert into _r values
 -- Inventory Manager
 ('inventory_manager','morning','{1,2,3,4,5,6}',1,'Check stock running low','Look for items close to running out and add them to the reorder list.','inventory',null),
 ('inventory_manager','morning','{0,1,2,3,4,5,6}',2,'Check today''s deliveries','Make sure each delivery has a rider and a time, and the customer knows.','shippingdelivery','deliveries'),
 ('inventory_manager','day','{1,2,3,4,5,6}',3,'Keep stock orders moving','MOZLYT and franchise orders that need stock: pack them or say when stock comes.','sl','orders'),
 ('inventory_manager','day','{1,4}',4,'Prepare purchase orders','Draft what to buy and from whom. The owner approves before anything is paid.','purchase',null),
 ('inventory_manager','evening','{6}',5,'Count the stock','Count what is on the shelf, update Inventory and explain any difference.','inventory',null),
 ('inventory_manager','evening','{1,2,3,4,5,6}',6,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('inventory_manager','evening','{5}',7,'Weekly stock note to the COO','Five lines in Messages: low stock, orders placed, deliveries late, differences, next week.','ws:chat',null),
 -- Marketing Lead
 ('marketing_lead','morning','{1}',1,'Plan the week''s posts and emails','Agree the week''s posts, pictures and customer email with the Marketing Officer.','socialmedia',null),
 ('marketing_lead','morning','{1,2,3,4,5,6}',2,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('marketing_lead','morning','{1,2,3,4,5,6}',3,'Check today''s posts before they go out','Read each post and picture. The owner presses Post now or Schedule.','socialmedia','posts'),
 ('marketing_lead','day','{1}',4,'Record last week''s ad results','For each client campaign: reach, clicks, leads and sales for last week.','adsspend',null),
 ('marketing_lead','day','{5}',5,'Prepare the customer email','Write it and test it. The owner sends campaigns.','emailmarketing',null),
 ('marketing_lead','evening','{1,2,3,4,5,6}',6,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('marketing_lead','evening','{5}',7,'Weekly marketing note to your head','Five lines in Messages: posts, emails, ads, enquiries they brought, next week.','ws:chat',null),
 -- Sales Team Lead
 ('sales_team_lead','morning','{1,2,3,4,5,6}',1,'Answer new consultations and gig orders','Every new consultation gets a reply today, by you or a Sales Representative.','leads','consultations'),
 ('sales_team_lead','morning','{1,2,3,4,5,6}',2,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('sales_team_lead','morning','{0,1,2,3,4,5,6}',3,'Confirm new MOZLYT orders','Check new orders are confirmed and moving.','sl','orders'),
 ('sales_team_lead','day','{1,2,3,4,5,6}',4,'Lead follow-ups due','Help with stuck leads and check each one has a next step and a date.','leads','leads_due'),
 ('sales_team_lead','day','{1}',5,'Check renewals this week','Subscriptions that renew this week: remind the client in good time.','subs',null),
 ('sales_team_lead','evening','{1,2,3,4,5,6}',6,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('sales_team_lead','evening','{5}',7,'Weekly sales note to your head','Five lines in Messages: new enquiries, clients won, orders, stuck leads, next week.','ws:chat',null),
 -- Director of Product
 ('product_director','morning','{1,2,3,4,5,6}',1,'Read new change requests','Decide which requests go into the next version and tell the client when.','requests',null),
 ('product_director','morning','{1}',2,'Plan the week''s product work','Agree the week''s product work with the Head of Technology and the Project Manager.','meetings',null),
 ('product_director','day','{1,2,3,4,5,6}',3,'Check the client sites','Look for failed deploys, domain problems and sites that need attention.','devhub',null),
 ('product_director','day','{3}',4,'Review product versions','Update what is planned, in progress and done in Product Lifecycle.','plm',null),
 ('product_director','day','{1,2,3,4,5,6}',5,'Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('product_director','evening','{1,2,3,4,5,6}',6,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('product_director','evening','{5}',7,'Weekly product note to the CEO','Five lines in Messages: what shipped, requests waiting, site problems, catalogue changes, next week.','ws:chat',null);

insert into public.position_routine_steps (position_id, part, days, sort, title, hint, app, counter)
select p.id, r.part, r.days, r.sort, r.title, r.hint, r.app, r.counter from _r r join public.positions p on p.code = r.code
 where not exists (select 1 from public.position_routine_steps x where x.position_id = p.id);

-- ---------- 3. targets (KPIs), from the KPI library ----------
insert into public.position_kpis (position_id, kpi_key, target, sort)
select p.id, s.k, l.default_target, s.o
  from (values
    ('inventory_manager', 'tasks_on_time', 1), ('inventory_manager', 'routine_done', 2),
    ('marketing_lead', 'new_leads_month', 1), ('marketing_lead', 'posts_week', 2), ('marketing_lead', 'campaigns_month', 3), ('marketing_lead', 'team_routine_done', 4),
    ('sales_team_lead', 'consult_1day', 1), ('sales_team_lead', 'company_win_rate', 2), ('sales_team_lead', 'team_tasks_on_time', 3), ('sales_team_lead', 'team_routine_done', 4),
    ('product_director', 'open_changes_old', 1), ('product_director', 'sites_up', 2), ('product_director', 'company_tasks_on_time', 3), ('product_director', 'routine_done', 4)
  ) s(code, k, o)
  join public.positions p on p.code = s.code
  join public.kpi_library l on l.key = s.k
on conflict (position_id, kpi_key) do nothing;

-- ---------- 4. Position apps (the tick gives the app's normal rights; sensitive ones never) ----------
insert into public.position_apps (position_id, app_no, level)
select p.id, v.app, v.lvl
  from (values
    ('inventory_manager', 26::smallint, 'manage'), ('inventory_manager', 29::smallint, 'manage'), ('inventory_manager', 66::smallint, 'manage'),
    ('inventory_manager', 19::smallint, 'manage'),
    ('marketing_lead', 59::smallint, 'manage'), ('marketing_lead', 58::smallint, 'manage'), ('marketing_lead', 81::smallint, 'manage'),
    ('marketing_lead', 47::smallint, 'use'), ('marketing_lead', 24::smallint, 'use'),
    ('sales_team_lead', 18::smallint, 'manage'), ('sales_team_lead', 19::smallint, 'manage'), ('sales_team_lead', 21::smallint, 'use'),
    ('sales_team_lead', 79::smallint, 'use'),
    ('product_director', 64::smallint, 'manage'), ('product_director', 80::smallint, 'use'), ('product_director', 22::smallint, 'use'),
    ('product_director', 10::smallint, 'use')
  ) v(code, app, lvl)
  join public.positions p on p.code = v.code
  join public.gov_applications a on a.app_no = v.app
on conflict (position_id, app_no) do nothing;

-- ---------- 5. rights the routine needs that belong to no app tick ----------
create temporary table _g (code text, perm text) on commit drop;
insert into _g values
 ('inventory_manager','meetings.view'),
 ('marketing_lead','meetings.view'), ('marketing_lead','work.assign'),
 ('sales_team_lead','meetings.view'), ('sales_team_lead','work.assign'),
 ('product_director','meetings.view'), ('product_director','work.assign'), ('product_director','work.review');
insert into public.permission_grants (permission, position_id, reason)
select g.perm, p.id, 'Needed for the position''s routine (1 Jan 2027)'
  from _g g join public.positions p on p.code = g.code
  join public.org_permissions k on k.key = g.perm and coalesce(k.sensitivity, 'normal') <> 'sensitive'
 where not exists (select 1 from public.permission_grants x where x.position_id = p.id and x.permission = g.perm and x.profile_id is null);

commit;
