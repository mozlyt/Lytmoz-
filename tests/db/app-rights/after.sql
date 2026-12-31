-- Before the app rights migration: Ama (Customer Service, position 15) gets these apps ticked.
insert into public.position_apps(position_id, app_no, level) values (15, 45, 'use'), (15, 21, 'manage'), (15, 32, 'use'), (15, 77, 'use'), (15, 75, 'use'), (15, 34, 'use'), (15, 48, 'use')
 on conflict (position_id, app_no) do update set level = excluded.level;
