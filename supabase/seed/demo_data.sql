-- Harmony demo data for the December 8 presentation.
--
-- Run it in the Supabase dashboard: SQL Editor → New query → paste → Run.
-- Best run the evening before (or the morning of) the demo: dates are relative to "today" in Denver,
-- so chores, bills and events land on the right days. It's safe to run again; each run starts fresh.
--
-- What it does, for the household that Rachel and Emma already share:
--   * renames it "Casa Girasol" (the invite code stays the same)
--   * clears everything left over from testing in that household (chores, wheel, bills, supplies,
--     events, reservations, complaints) — nothing in any other household is touched
--   * fills it with a week of realistic activity, with plenty done by Emma so Rachel's phone shows
--     things happening across accounts: an invite, a time change request, a takeover request,
--     a wheel change waiting for Rachel's vote, an anonymous complaint, money owed both ways.
--
-- The household is found by its two members: the one who joined first is Rachel, the second is Emma.

do $$
declare
    tz constant text := 'America/Denver';
    today date := (now() at time zone tz)::date;
    monday date;
    hid uuid;
    rachel uuid;
    emma uuid;
    turn int := 2;            -- the wheel has turned twice before this week
    s_kitchen uuid; s_bathroom uuid; s_living uuid; s_deep uuid;
    w_sweep uuid; w_counters uuid; w_bath uuid; w_trash uuid; w_vacuum uuid; w_plants uuid; w_oven uuid; w_fridge uuid;
    e_movie uuid; e_grocery uuid; e_meeting uuid;
    r_living uuid;
    b_wifi uuid; b_power uuid; b_rent uuid;
    change_id uuid;
    complaint_id uuid;

begin
    -- Find the household with exactly these two current roommates (the test household).
    select r.household_id into hid
    from public.roommates r
    where r.left_at is null
    group by r.household_id
    having count(*) = 2
    order by min(r.joined_at) desc
    limit 1;
    if hid is null then
        raise exception 'No household with two roommates found. Sign up Rachel and Emma and join the same household first.';
    end if;
    select id into rachel from public.roommates where household_id = hid and left_at is null order by joined_at asc limit 1;
    select id into emma from public.roommates where household_id = hid and left_at is null order by joined_at desc limit 1;

    -- Start the wheel on a Monday two weeks back, so this is turn 2 and everyone has a slice.
    monday := today - ((extract(isodow from today)::int + 6) % 7);
    update public.households set name = 'Casa Girasol', wheel_frequency = 'weekly', wheel_start_date = monday - 14 where id = hid;
    update public.roommates set is_home = true where household_id = hid;
    -- Put the demo names back in case they were changed while testing.
    update public.profiles set name = 'Rachel', initials = 'R' where id = (select profile_id from public.roommates where id = rachel);
    update public.profiles set name = 'Emma', initials = 'E' where id = (select profile_id from public.roommates where id = emma);

    -- Clear leftovers from testing (children go with their parents).
    delete from public.complaints where household_id = hid;
    delete from public.wheel_changes where household_id = hid;
    delete from public.reservations where household_id = hid;
    delete from public.events where household_id = hid;
    delete from public.bills where household_id = hid;
    delete from public.supplies where household_id = hid;
    delete from public.chores where household_id = hid;
    delete from public.slices where household_id = hid;

    -- ---------------------------------------------------------------- Chore wheel
    -- Owner of slice p on turn t is roommate number (p + t) % 2 in join order (0 = Rachel, 1 = Emma).
    -- On turn 2: positions 0 and 2 → Rachel, positions 1 and 3 → Emma.
    insert into public.slices (household_id, name, position) values (hid, 'Kitchen', 0) returning id into s_kitchen;
    insert into public.slices (household_id, name, position) values (hid, 'Bathroom', 1) returning id into s_bathroom;
    insert into public.slices (household_id, name, position) values (hid, 'Living room', 2) returning id into s_living;
    insert into public.slices (household_id, name, position) values (hid, 'Deep clean', 3) returning id into s_deep;

    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_kitchen, 'Sweep and mop', 'bubbles.and.sparkles.fill') returning id into w_sweep;
    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_kitchen, 'Wipe the counters', 'hands.and.sparkles') returning id into w_counters;
    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_bathroom, 'Clean the bathroom', 'bathtub.fill') returning id into w_bath;
    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_bathroom, 'Take out the trash', 'trash.fill') returning id into w_trash;
    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_living, 'Vacuum the living room', 'sofa.fill') returning id into w_vacuum;
    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_living, 'Water the plants', 'leaf.fill') returning id into w_plants;
    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_deep, 'Clean the oven', 'oven') returning id into w_oven;
    insert into public.wheel_chores (household_id, slice_id, title, symbol) values (hid, s_deep, 'Clean the fridge', 'refrigerator.fill') returning id into w_fridge;

    -- Turns 0 and 1: everything got done, by whoever owned it then. That gives Rachel a 2-week streak.
    insert into public.wheel_check_offs (household_id, wheel_chore_id, turn_index, roommate_id, checked_at)
    select hid, wc.id, t.turn_index,
           case when ((s.position + t.turn_index) % 2) = 0 then rachel else emma end,
           ((monday - 14 + 7 * t.turn_index + 4) + time '18:00') at time zone tz
    from public.wheel_chores wc
    join public.slices s on s.id = wc.slice_id
    cross join (values (0), (1)) as t(turn_index)
    where wc.household_id = hid;

    -- This week: Emma has already done two of hers. Rachel's are still open (that's the demo).
    insert into public.wheel_check_offs (household_id, wheel_chore_id, turn_index, roommate_id, checked_at) values
        (hid, w_bath, turn, emma, ((today - 1) + time '10:15') at time zone tz),
        (hid, w_oven, turn, emma, ((today - 1) + time '16:40') at time zone tz);

    -- Emma suggests adding a wheel chore; it's waiting for Rachel's vote.
    insert into public.wheel_changes (household_id, kind, slice_id, new_title, new_symbol, proposer_id, created_at, expires_at)
    values (hid, 'add', s_living, 'Clean the windows', 'window.vertical.closed', emma,
            now() - interval '5 hours', now() + interval '6 days 19 hours')
    returning id into change_id;
    insert into public.votes (household_id, wheel_change_id, roommate_id, approve) values (hid, change_id, emma, true);

    -- ---------------------------------------------------------------- Chores
    insert into public.chores (household_id, title, symbol, room, due_at, has_due_time, is_done, done_at, is_private, creator_id, owner_id) values
        -- Rachel's
        (hid, 'Do my dishes', 'fork.knife', 'kitchen', (today + time '20:00') at time zone tz, true, false, null, false, rachel, rachel),
        (hid, 'Take out the recycling', 'arrow.3.trianglepath', 'kitchen', ((today + 1) + time '08:30') at time zone tz, true, false, null, false, rachel, rachel),
        (hid, 'Do the laundry', 'washer.fill', 'other', ((today + 2) + time '00:00') at time zone tz, false, false, null, false, rachel, rachel),
        (hid, 'Make my bed', 'bed.double.fill', 'other', (today + time '00:00') at time zone tz, false, true, now() - interval '3 hours', true, rachel, rachel),
        (hid, 'Call the landlord about the sink', 'sparkles', 'kitchen', ((today + 1) + time '00:00') at time zone tz, false, false, null, true, rachel, rachel),
        -- Emma's
        (hid, 'Wash the bath mats', 'washer.fill', 'bathroom', ((today - 1) + time '00:00') at time zone tz, false, true, now() - interval '20 hours', false, emma, emma),
        (hid, 'Dust the bookshelf', 'sofa.fill', 'livingRoom', ((today + 1) + time '00:00') at time zone tz, false, false, null, false, emma, emma),
        (hid, 'Clean out my shelf in the fridge', 'refrigerator.fill', 'kitchen', ((today + 3) + time '00:00') at time zone tz, false, false, null, true, emma, emma);
    -- Emma's late one.
    insert into public.chores (household_id, title, symbol, room, due_at, has_due_time, is_done, is_private, creator_id, owner_id)
    values (hid, 'Wipe down the stove', 'flame.fill', 'kitchen', ((today - 2) + time '00:00') at time zone tz, false, false, false, emma, emma);

    -- ---------------------------------------------------------------- Complaint
    -- Filed by Emma about Rachel's wheel chore. Rachel sees it, but not who wrote it.
    insert into public.complaints (household_id, wheel_chore_id, text, created_at)
    values (hid, w_counters, 'The counters have crumbs all over them again.', now() - interval '2 hours')
    returning id into complaint_id;
    insert into public.complaint_authors (complaint_id, roommate_id) values (complaint_id, emma);

    -- ---------------------------------------------------------------- Bills
    -- Emma paid the Wi-Fi: Rachel owes her.
    insert into public.bills (household_id, title, kind, amount, due_date, payer_id)
    values (hid, 'Wi‑Fi', 'wifi', 60.00, today + 3, emma) returning id into b_wifi;
    insert into public.shares (household_id, bill_id, roommate_id, amount, is_settled, settled_at) values
        (hid, b_wifi, emma, 30.00, true, now() - interval '1 day'),
        (hid, b_wifi, rachel, 30.00, false, null);
    -- Rachel paid electricity: Emma owes her, and it's overdue.
    insert into public.bills (household_id, title, kind, amount, due_date, payer_id)
    values (hid, 'Electricity', 'power', 84.50, today - 2, rachel) returning id into b_power;
    insert into public.shares (household_id, bill_id, roommate_id, amount, is_settled, settled_at) values
        (hid, b_power, rachel, 42.25, true, now() - interval '6 days'),
        (hid, b_power, emma, 42.25, false, null);
    -- Rent: Rachel paid, Emma already paid her back.
    insert into public.bills (household_id, title, kind, amount, due_date, payer_id)
    values (hid, 'December rent', 'rent', 1850.00, today - 1, rachel) returning id into b_rent;
    insert into public.shares (household_id, bill_id, roommate_id, amount, is_settled, settled_at) values
        (hid, b_rent, rachel, 925.00, true, now() - interval '3 days'),
        (hid, b_rent, emma, 925.00, true, now() - interval '1 day');

    -- ---------------------------------------------------------------- Supplies
    insert into public.supplies (household_id, name, buyer_id, is_bought, bought_at, created_at) values
        (hid, 'Dish soap', emma, false, null, now() - interval '1 day'),
        (hid, 'Paper towels', rachel, false, null, now() - interval '20 hours'),
        (hid, 'Oat milk', null, false, null, now() - interval '3 hours'),
        (hid, 'Eggs', emma, false, null, now() - interval '2 hours'),
        (hid, 'Toilet paper', emma, true, now() - interval '1 day', now() - interval '3 days'),
        (hid, 'Sponges', rachel, true, now() - interval '4 days', now() - interval '5 days');

    -- ---------------------------------------------------------------- Calendar
    -- Emma's movie night tonight; Rachel hasn't answered yet.
    insert into public.events (household_id, title, start_at, end_at, color, creator_id)
    values (hid, 'Movie night', (today + time '20:30') at time zone tz, (today + time '22:30') at time zone tz, 'rose', emma)
    returning id into e_movie;
    insert into public.invites (household_id, event_id, roommate_id, rsvp) values (hid, e_movie, rachel, 'pending');

    -- Rachel's grocery run tomorrow; Emma's coming but asked to push it an hour.
    insert into public.events (household_id, title, start_at, end_at, color, creator_id)
    values (hid, 'Grocery run', ((today + 1) + time '17:00') at time zone tz, ((today + 1) + time '18:00') at time zone tz, 'leaf', rachel)
    returning id into e_grocery;
    insert into public.invites (household_id, event_id, roommate_id, rsvp) values (hid, e_grocery, emma, 'yes');
    insert into public.time_changes (household_id, event_id, requester_id, proposed_start, proposed_end, message)
    values (hid, e_grocery, emma, ((today + 1) + time '18:00') at time zone tz, ((today + 1) + time '19:00') at time zone tz,
            'I have class until 5:30');

    -- House meeting later this week; Emma said yes.
    insert into public.events (household_id, title, start_at, end_at, color, creator_id)
    values (hid, 'House meeting · bills and chores', ((today + 3) + time '19:00') at time zone tz, ((today + 3) + time '20:00') at time zone tz, 'butter', rachel)
    returning id into e_meeting;
    insert into public.invites (household_id, event_id, roommate_id, rsvp) values (hid, e_meeting, emma, 'yes');

    -- Bathroom schedule, every morning.
    insert into public.reservations (household_id, room, start_at, end_at, repeat, roommate_id) values
        (hid, 'bathroom', ((today - 7) + time '07:30') at time zone tz, ((today - 7) + time '08:00') at time zone tz, 'daily', rachel),
        (hid, 'bathroom', ((today - 7) + time '08:00') at time zone tz, ((today - 7) + time '08:30') at time zone tz, 'daily', emma);
    -- Emma has the kitchen tomorrow evening.
    insert into public.reservations (household_id, room, start_at, end_at, roommate_id) values
        (hid, 'kitchen', ((today + 1) + time '19:00') at time zone tz, ((today + 1) + time '20:30') at time zone tz, emma);
    -- Rachel reserved the living room; Emma asked to take it over.
    insert into public.reservations (household_id, room, start_at, end_at, roommate_id)
    values (hid, 'livingRoom', ((today + 2) + time '19:00') at time zone tz, ((today + 2) + time '22:00') at time zone tz, rachel)
    returning id into r_living;
    insert into public.takeovers (household_id, reservation_id, requester_id, message)
    values (hid, r_living, emma, 'Can I have the living room? My study group is coming over.');

    raise notice 'Demo data ready in Casa Girasol (household %).', hid;
end $$;
