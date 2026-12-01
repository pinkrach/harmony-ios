-- Acceptance checks from docs/spec.md, run against the migration with fake users.
\set ON_ERROR_STOP 1
\set QUIET 1
insert into auth.users (id) values
  ('00000000-0000-0000-0000-00000000000a'), ('00000000-0000-0000-0000-00000000000b'), ('00000000-0000-0000-0000-00000000000c'),
  ('00000000-0000-0000-0000-000000000001'), ('00000000-0000-0000-0000-000000000002'), ('00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-000000000004'), ('00000000-0000-0000-0000-000000000005');

create function public.t_as(u text) returns void language sql as $$ select set_config('request.jwt.claim.sub', u, false) $$;
create function public.t_check(label text, ok boolean) returns void language plpgsql as $$
begin raise notice '% %', case when ok then 'PASS' else 'FAIL' end, label; end $$;
create function public.t_expect_error(label text, stmt text) returns void language plpgsql as $$
begin execute stmt; raise notice 'FAIL % (no error)', label;
exception when others then raise notice 'PASS % (%)', label, sqlerrm; end $$;
grant execute on function public.t_as, public.t_check, public.t_expect_error to authenticated;

set role authenticated;

-- A creates the household; B joins.
select public.t_as('00000000-0000-0000-0000-00000000000a');
select public.ensure_profile('Ana');
select public.create_household('Casa Girasol', '3BB2FF') as hid \gset
select invite_code as code from public.households where id = :'hid' \gset
select set_config('t.code', :'code', false), set_config('t.hid', :'hid', false);
select public.t_check('invite code looks like CAS-1234', :'code' ~ '^[A-Z]{3}-[0-9]{4}$');
select public.t_check('starter wheel has 2 slices', (select count(*) from public.slices) = 2);

select public.t_as('00000000-0000-0000-0000-00000000000b');
select public.ensure_profile('Ben');
select public.t_check('B sees no household before joining', (select count(*) from public.households) = 0);
select public.t_expect_error('color already taken is refused', format('select public.join_household(%L, %L)', current_setting('t.code'), '3bb2ff'));
select public.t_expect_error('wrong invite code is refused', $q$select public.join_household('NOPE-0000', 'FF8A80')$q$);
select public.join_household(lower(:'code'), 'FF8A80');
select public.t_check('B joined and sees 2 roommates', (select count(*) from public.roommates) = 2);
select public.t_expect_error('cannot join a second household', format('select public.create_household(%L, %L)', 'Other', 'FFC83D'));

-- Check 2: private chores.
select public.t_as('00000000-0000-0000-0000-00000000000a');
select public.my_roommate_id(:'hid') as a_id \gset
insert into public.chores (household_id, title, room, due_at, is_private, creator_id, owner_id)
values (:'hid', 'Make my bed', 'other', now(), true, :'a_id', :'a_id'),
       (:'hid', 'Do the dishes', 'kitchen', now() + interval '1 day', false, :'a_id', :'a_id');
select public.t_check('A sees both chores', (select count(*) from public.chores) = 2);
select public.t_as('00000000-0000-0000-0000-00000000000b');
select public.t_check('B sees only the shared chore', (select count(*) from public.chores) = 1);
update public.chores set title = 'hacked' where is_private;
select public.t_as('00000000-0000-0000-0000-00000000000a');
select public.t_check('B could not edit A''s private chore', (select title from public.chores where is_private) = 'Make my bed');

-- Check 3: complaint authors stay hidden.
select public.t_as('00000000-0000-0000-0000-00000000000b');
select id as chore_id from public.chores where title = 'Do the dishes' \gset
select public.file_complaint(:'hid', :'chore_id', null, 'Dishes since Sunday') as complaint_id \gset
select public.t_check('B (author) can see own author row', (select count(*) from public.complaint_authors) = 1);
select public.t_as('00000000-0000-0000-0000-00000000000a');
select public.t_check('A sees the complaint', (select count(*) from public.complaints) = 1);
select public.t_check('A cannot see who wrote it', (select count(*) from public.complaint_authors) = 0);
select public.file_complaint(:'hid', :'chore_id', null, 'Again!');
select public.t_check('second complaint about the same chore adds a +1', (select plus_ones from public.complaints) = 1);
select public.t_expect_error('A cannot withdraw B''s complaint', format('select public.withdraw_complaint(%L)', :'complaint_id'));

-- Check 4: reservations never overlap in the same room.
insert into public.reservations (household_id, room, start_at, end_at, repeat, roommate_id)
values (:'hid', 'bathroom', date_trunc('day', now()) + interval '8 hours', date_trunc('day', now()) + interval '8 hours 30 minutes', 'daily', :'a_id');
select public.t_as('00000000-0000-0000-0000-00000000000b');
select public.my_roommate_id(:'hid') as b_id \gset
select set_config('t.b', :'b_id', false);
select public.t_expect_error('overlapping bathroom slot tomorrow is refused', format(
  $q$insert into public.reservations (household_id, room, start_at, end_at, roommate_id)
     values (%L, 'bathroom', date_trunc('day', now()) + interval '1 day 8 hours 15 minutes', date_trunc('day', now()) + interval '1 day 8 hours 45 minutes', %L)$q$,
  current_setting('t.hid'), current_setting('t.b')));
insert into public.reservations (household_id, room, start_at, end_at, roommate_id)
values (:'hid', 'bathroom', date_trunc('day', now()) + interval '1 day 8 hours 30 minutes', date_trunc('day', now()) + interval '1 day 9 hours', :'b_id');
select public.t_check('back-to-back slot (8:30 right after 8:30) is allowed', (select count(*) from public.reservations) = 2);
insert into public.reservations (household_id, room, start_at, end_at, roommate_id)
values (:'hid', 'kitchen', date_trunc('day', now()) + interval '1 day 8 hours 15 minutes', date_trunc('day', now()) + interval '1 day 8 hours 45 minutes', :'b_id');
select public.t_check('same time in a different room is allowed', (select count(*) from public.reservations) = 3);

-- Check 5: wheel changes need everyone; one no kills them.
select id as slice_id from public.slices where position = 0 \gset
select public.propose_wheel_change(:'hid', 'add', :'slice_id', null, 'Clean the windows', 'window.vertical.closed') as change1 \gset
select public.t_check('change waits for B', (select status from public.wheel_changes where id = :'change1') = 'open');
select public.t_as('00000000-0000-0000-0000-00000000000a');
select public.t_check('A voting yes applies it', public.cast_vote(:'change1', true) = 'applied');
select public.t_check('the wheel chore was added', (select count(*) from public.wheel_chores) = 3);
select public.propose_wheel_change(:'hid', 'frequency', null, null, null, null, 'monthly') as change2 \gset
select public.t_as('00000000-0000-0000-0000-00000000000b');
select public.t_check('B voting no rejects it', public.cast_vote(:'change2', false) = 'rejected');
select public.t_check('frequency unchanged', (select wheel_frequency from public.households) = 'weekly');
select public.t_expect_error('cannot insert a wheel change directly', format(
  $q$insert into public.wheel_changes (household_id, kind, proposer_id) values (%L, 'add', %L)$q$, current_setting('t.hid'), current_setting('t.b')));

-- Shares: only the one who owes, or the payer, can settle.
select public.t_as('00000000-0000-0000-0000-00000000000a');
insert into public.bills (household_id, title, kind, amount, due_date, payer_id) values (:'hid', 'Wi-Fi', 'wifi', 74, current_date, :'a_id') returning id as bill_id \gset
insert into public.shares (household_id, bill_id, roommate_id, amount, is_settled) values (:'hid', :'bill_id', :'a_id', 37, true), (:'hid', :'bill_id', :'b_id', 37, false);
select public.t_as('00000000-0000-0000-0000-00000000000b');
update public.shares set is_settled = true where roommate_id = :'b_id';
select public.t_check('B can settle B''s own share', (select is_settled from public.shares where roommate_id = :'b_id'));

-- Outsider C sees nothing at all.
select public.t_as('00000000-0000-0000-0000-00000000000c');
select public.ensure_profile('Cam');
select public.t_check('outsider sees no chores, complaints or bills',
  (select count(*) from public.chores) + (select count(*) from public.complaints) + (select count(*) from public.bills) = 0);

-- Check 7: a 7th person is refused.
select public.join_household(:'code', 'FFC83D');
select public.t_as('00000000-0000-0000-0000-000000000001'); select public.ensure_profile('D1'); select public.join_household(:'code', 'FF8FC0');
select public.t_as('00000000-0000-0000-0000-000000000002'); select public.ensure_profile('D2'); select public.join_household(:'code', 'A8E6CF');
select public.t_as('00000000-0000-0000-0000-000000000003'); select public.ensure_profile('D3'); select public.join_household(:'code', 'FFD3B6');
select public.t_check('household now has 6', (select count(*) from public.roommates where left_at is null) = 6);
select public.t_as('00000000-0000-0000-0000-000000000004'); select public.ensure_profile('D4');
select public.t_expect_error('7th person is refused', format('select public.join_household(%L, %L)', current_setting('t.code'), 'C3B1E1'));

-- Leaving: open chores become unassigned, events lose their creator, and a full house frees a spot.
select public.t_as('00000000-0000-0000-0000-00000000000a');
insert into public.events (household_id, title, start_at, end_at, creator_id) values (:'hid', 'Movie night', now() + interval '1 day', now() + interval '1 day 2 hours', :'a_id');
select public.leave_household(:'hid');
select public.t_check('A no longer sees the household', (select count(*) from public.households) = 0);
select public.t_as('00000000-0000-0000-0000-00000000000b');
select public.t_check('A''s open shared chore is now unassigned', (select owner_id is null from public.chores where title = 'Do the dishes'));
select public.t_check('A''s private chore is gone', (select count(*) from public.chores) = 1);
select public.t_check('A''s event stays with no creator', (select creator_id is null from public.events));
select public.t_check('A still shows as a former roommate', (select count(*) from public.roommates where left_at is not null) = 1);
select public.t_check('B can still read A''s name', (select count(*) from public.profiles where name = 'Ana') = 1);
