-- Harmony: initial schema
--
-- Run this once in the Supabase dashboard: SQL Editor → New query → paste → Run.
-- Table and column names follow CONTEXT.md and docs/hw8-data-design.md (in snake_case).
--
-- Privacy is enforced here with row-level security (RLS), not just hidden in the app:
--   * You only see households you're a current roommate of.
--   * A private chore is visible only to the roommate who created it.
--   * A complaint's author lives in a separate table that only the author can read.
-- Rules that span several rows run in database functions (join, vote, file a complaint...).

-- ============================================================================
-- Tables
-- ============================================================================

create table public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    name text not null check (char_length(name) between 1 and 40),
    initials text not null check (char_length(initials) between 1 and 3),
    notify_chores boolean not null default true,
    notify_calendar boolean not null default true,
    notify_money boolean not null default true,
    created_at timestamptz not null default now()
);

create table public.households (
    id uuid primary key default gen_random_uuid(),
    name text not null check (char_length(name) between 1 and 40),
    invite_code text not null unique,
    wheel_frequency text not null default 'weekly' check (wheel_frequency in ('daily', 'weekly', 'monthly', 'quarterly')),
    wheel_start_date date not null default current_date,
    created_at timestamptz not null default now()
);

create table public.roommates (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    profile_id uuid not null references public.profiles (id) on delete cascade,
    color_hex text not null check (color_hex ~ '^[0-9A-Fa-f]{6}$'),
    is_home boolean not null default true,
    joined_at timestamptz not null default now(),
    left_at timestamptz
);
-- A person is a current roommate of at most one household, and colors are unique among current roommates.
create unique index roommates_one_household on public.roommates (profile_id) where left_at is null;
create unique index roommates_unique_color on public.roommates (household_id, upper(color_hex)) where left_at is null;

create table public.chores (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    title text not null check (char_length(title) between 1 and 60),
    symbol text not null default 'sparkles',
    room text not null check (room in ('kitchen', 'livingRoom', 'bathroom', 'other')),
    due_at timestamptz not null,
    has_due_time boolean not null default false,
    is_done boolean not null default false,
    done_at timestamptz,
    is_private boolean not null default false,
    creator_id uuid not null references public.roommates (id),
    owner_id uuid references public.roommates (id),
    created_at timestamptz not null default now(),
    -- A private chore always belongs to whoever created it.
    check (not is_private or owner_id = creator_id)
);

create table public.slices (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null,
    position int not null,
    unique (household_id, position)
);

create table public.wheel_chores (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    slice_id uuid not null references public.slices (id) on delete cascade,
    title text not null check (char_length(title) between 1 and 60),
    symbol text not null default 'sparkles'
);

create table public.wheel_check_offs (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    wheel_chore_id uuid not null references public.wheel_chores (id) on delete cascade,
    turn_index int not null,
    roommate_id uuid not null references public.roommates (id),
    checked_at timestamptz not null default now(),
    unique (wheel_chore_id, turn_index)
);

create table public.wheel_changes (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    kind text not null check (kind in ('add', 'remove', 'frequency')),
    status text not null default 'open' check (status in ('open', 'applied', 'rejected', 'expired')),
    slice_id uuid references public.slices (id) on delete cascade,
    wheel_chore_id uuid references public.wheel_chores (id) on delete cascade,
    new_title text,
    new_symbol text,
    new_frequency text check (new_frequency in ('daily', 'weekly', 'monthly', 'quarterly')),
    proposer_id uuid not null references public.roommates (id),
    created_at timestamptz not null default now(),
    expires_at timestamptz not null default now() + interval '7 days'
);

create table public.votes (
    household_id uuid not null references public.households (id) on delete cascade,
    wheel_change_id uuid not null references public.wheel_changes (id) on delete cascade,
    roommate_id uuid not null references public.roommates (id),
    approve boolean not null,
    primary key (wheel_change_id, roommate_id)
);

create table public.complaints (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    chore_id uuid references public.chores (id) on delete cascade,
    wheel_chore_id uuid references public.wheel_chores (id) on delete cascade,
    text text not null check (char_length(text) between 1 and 280),
    created_at timestamptz not null default now(),
    is_resolved boolean not null default false,
    plus_ones int not null default 0,
    check ((chore_id is null) <> (wheel_chore_id is null))
);

-- Who wrote each complaint. Only the author can ever read their own row.
create table public.complaint_authors (
    complaint_id uuid primary key references public.complaints (id) on delete cascade,
    roommate_id uuid not null references public.roommates (id)
);

create table public.bills (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    title text not null,
    kind text not null check (kind in ('wifi', 'power', 'water', 'rent', 'gas', 'other')),
    amount numeric(10, 2) not null check (amount > 0),
    due_date date not null,
    payer_id uuid not null references public.roommates (id),
    created_at timestamptz not null default now()
);

create table public.shares (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    bill_id uuid not null references public.bills (id) on delete cascade,
    roommate_id uuid not null references public.roommates (id),
    amount numeric(10, 2) not null check (amount >= 0),
    is_settled boolean not null default false,
    settled_at timestamptz,
    unique (bill_id, roommate_id)
);

create table public.supplies (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null check (char_length(name) between 1 and 40),
    buyer_id uuid references public.roommates (id),
    is_bought boolean not null default false,
    bought_at timestamptz,
    created_at timestamptz not null default now()
);

create table public.events (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    title text not null check (char_length(title) between 1 and 60),
    start_at timestamptz not null,
    end_at timestamptz not null,
    color text not null default 'brand' check (color in ('brand', 'butter', 'sky', 'rose', 'leaf')),
    repeat text not null default 'none' check (repeat in ('none', 'daily', 'weekdays', 'weekends', 'weekly')),
    repeat_until date,
    creator_id uuid references public.roommates (id) on delete set null,
    check (end_at > start_at)
);

create table public.invites (
    household_id uuid not null references public.households (id) on delete cascade,
    event_id uuid not null references public.events (id) on delete cascade,
    roommate_id uuid not null references public.roommates (id),
    rsvp text not null default 'pending' check (rsvp in ('pending', 'yes', 'no')),
    primary key (event_id, roommate_id)
);

create table public.time_changes (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    event_id uuid not null references public.events (id) on delete cascade,
    requester_id uuid not null references public.roommates (id),
    proposed_start timestamptz not null,
    proposed_end timestamptz not null,
    message text,
    status text not null default 'open' check (status in ('open', 'accepted', 'declined')),
    created_at timestamptz not null default now(),
    check (proposed_end > proposed_start)
);
-- At most one open time change per event.
create unique index time_changes_one_open on public.time_changes (event_id) where status = 'open';

create table public.reservations (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    room text not null check (room in ('kitchen', 'livingRoom', 'bathroom', 'other')),
    start_at timestamptz not null,
    end_at timestamptz not null,
    repeat text not null default 'none' check (repeat in ('none', 'daily', 'weekdays', 'weekends', 'weekly')),
    repeat_until date,
    roommate_id uuid not null references public.roommates (id),
    event_id uuid references public.events (id) on delete cascade,
    check (end_at > start_at)
);

create table public.takeovers (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null references public.households (id) on delete cascade,
    reservation_id uuid not null references public.reservations (id) on delete cascade,
    requester_id uuid not null references public.roommates (id),
    message text,
    status text not null default 'open' check (status in ('open', 'accepted', 'declined')),
    created_at timestamptz not null default now()
);
-- At most one open takeover per reservation.
create unique index takeovers_one_open on public.takeovers (reservation_id) where status = 'open';

-- ============================================================================
-- Helpers used by the privacy rules
-- ============================================================================

-- Am I a current roommate of this household? (security definer so policies on roommates don't loop.)
create function public.is_member(hid uuid) returns boolean
language sql stable security definer set search_path = public as $$
    select exists (
        select 1 from public.roommates
        where household_id = hid and profile_id = auth.uid() and left_at is null
    );
$$;

-- My current roommate id in a household, or null.
create function public.my_roommate_id(hid uuid) returns uuid
language sql stable security definer set search_path = public as $$
    select id from public.roommates
    where household_id = hid and profile_id = auth.uid() and left_at is null;
$$;

-- ============================================================================
-- Row-level security
-- ============================================================================

alter table public.profiles enable row level security;
alter table public.households enable row level security;
alter table public.roommates enable row level security;
alter table public.chores enable row level security;
alter table public.slices enable row level security;
alter table public.wheel_chores enable row level security;
alter table public.wheel_check_offs enable row level security;
alter table public.wheel_changes enable row level security;
alter table public.votes enable row level security;
alter table public.complaints enable row level security;
alter table public.complaint_authors enable row level security;
alter table public.bills enable row level security;
alter table public.shares enable row level security;
alter table public.supplies enable row level security;
alter table public.events enable row level security;
alter table public.invites enable row level security;
alter table public.time_changes enable row level security;
alter table public.reservations enable row level security;
alter table public.takeovers enable row level security;

-- Profiles: your own, plus the people you've lived with (so former roommates' names still show).
create policy "read own and housemates' profiles" on public.profiles for select using (
    id = auth.uid() or exists (
        select 1 from public.roommates r
        where r.profile_id = profiles.id and public.is_member(r.household_id)
    )
);
create policy "create own profile" on public.profiles for insert with check (id = auth.uid());
create policy "update own profile" on public.profiles for update using (id = auth.uid());

-- Households and roommates: members only. Creating and joining go through functions below.
create policy "members read household" on public.households for select using (public.is_member(id));
create policy "members update household" on public.households for update using (public.is_member(id));
create policy "members read roommates" on public.roommates for select using (public.is_member(household_id));
create policy "update own roommate row" on public.roommates for update using (profile_id = auth.uid());

-- Chores: private ones only for their creator.
create policy "read chores" on public.chores for select using (
    public.is_member(household_id) and (not is_private or creator_id = public.my_roommate_id(household_id))
);
create policy "add chores" on public.chores for insert with check (
    public.is_member(household_id) and creator_id = public.my_roommate_id(household_id)
);
create policy "update chores" on public.chores for update using (
    public.is_member(household_id) and (not is_private or creator_id = public.my_roommate_id(household_id))
);
create policy "delete own chores" on public.chores for delete using (creator_id = public.my_roommate_id(household_id));

-- Most tables: any current roommate can read and write their household's rows.
do $$
declare t text;
begin
    foreach t in array array['slices', 'wheel_chores', 'wheel_check_offs', 'bills', 'supplies', 'events', 'invites', 'reservations']
    loop
        execute format('create policy "members read" on public.%I for select using (public.is_member(household_id))', t);
        execute format('create policy "members add" on public.%I for insert with check (public.is_member(household_id))', t);
        execute format('create policy "members update" on public.%I for update using (public.is_member(household_id))', t);
        execute format('create policy "members delete" on public.%I for delete using (public.is_member(household_id))', t);
    end loop;
end $$;

-- Wheel changes and votes: read here, written only through propose_wheel_change() and cast_vote().
create policy "members read" on public.wheel_changes for select using (public.is_member(household_id));
create policy "members read" on public.votes for select using (public.is_member(household_id));

-- Complaints: everyone in the house reads them; writing goes through file_complaint().
create policy "members read" on public.complaints for select using (public.is_member(household_id));
create policy "members resolve" on public.complaints for update using (public.is_member(household_id));
-- The author table is readable only by the author.
create policy "authors read their own" on public.complaint_authors for select using (
    roommate_id in (select id from public.roommates where profile_id = auth.uid())
);

-- Shares: settled by the one who owes, the payer, or anyone if the one who owes has left.
create policy "members read" on public.shares for select using (public.is_member(household_id));
create policy "members add" on public.shares for insert with check (public.is_member(household_id));
create policy "settle shares" on public.shares for update using (
    public.is_member(household_id) and (
        roommate_id = public.my_roommate_id(household_id)
        or exists (select 1 from public.bills b where b.id = bill_id and b.payer_id = public.my_roommate_id(household_id))
        or exists (select 1 from public.roommates r where r.id = roommate_id and r.left_at is not null)
    )
);

-- Time changes: anyone asks; only the event's creator answers.
create policy "members read" on public.time_changes for select using (public.is_member(household_id));
create policy "ask to move" on public.time_changes for insert with check (requester_id = public.my_roommate_id(household_id));
create policy "creator answers" on public.time_changes for update using (
    exists (select 1 from public.events e where e.id = event_id and e.creator_id = public.my_roommate_id(household_id))
);

-- Takeovers: anyone asks; only the reservation's holder answers.
create policy "members read" on public.takeovers for select using (public.is_member(household_id));
create policy "ask for it" on public.takeovers for insert with check (requester_id = public.my_roommate_id(household_id));
create policy "holder answers" on public.takeovers for update using (
    exists (select 1 from public.reservations r where r.id = reservation_id and r.roommate_id = public.my_roommate_id(household_id))
);

-- ============================================================================
-- Reservations never overlap in the same room (repeats included)
-- ============================================================================

create function public.occurs_on(first_day timestamptz, rule text, until_day date, day date) returns boolean
language sql immutable as $$
    select case
        when day = first_day::date then true
        when rule = 'none' or day < first_day::date then false
        when until_day is not null and day > until_day then false
        when rule = 'daily' then true
        when rule = 'weekdays' then extract(isodow from day) between 1 and 5
        when rule = 'weekends' then extract(isodow from day) in (6, 7)
        when rule = 'weekly' then extract(isodow from day) = extract(isodow from first_day)
        else false
    end;
$$;

create function public.check_reservation_overlap() returns trigger
language plpgsql security definer set search_path = public as $$
declare
    other public.reservations;
    day date;
    horizon int;
begin
    horizon := case when new.repeat = 'none' then 0 else 60 end;
    for other in
        select * from public.reservations
        where household_id = new.household_id and room = new.room and id <> new.id
    loop
        for day in select generate_series(new.start_at::date, new.start_at::date + greatest(horizon, case when other.repeat = 'none' then 0 else 60 end), interval '1 day')::date
        loop
            if public.occurs_on(new.start_at, new.repeat, new.repeat_until, day)
               and public.occurs_on(other.start_at, other.repeat, other.repeat_until, day)
               and (day + new.start_at::time) < (day + other.end_at::time)
               and (day + other.start_at::time) < (day + new.end_at::time) then
                raise exception 'reservation_conflict' using detail = other.id::text;
            end if;
        end loop;
    end loop;
    return new;
end;
$$;

create trigger reservations_no_overlap
    before insert or update of room, start_at, end_at, repeat, repeat_until on public.reservations
    for each row execute function public.check_reservation_overlap();

-- ============================================================================
-- Functions the app calls (supabase.rpc)
-- ============================================================================

-- Profile row for a new account. The app calls it right after sign-up.
create function public.ensure_profile(p_name text) returns void
language sql security definer set search_path = public as $$
    insert into public.profiles (id, name, initials)
    values (auth.uid(), p_name, upper(left(p_name, 1)))
    on conflict (id) do update set name = excluded.name, initials = excluded.initials;
$$;

create function public.create_household(p_name text, p_color text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
    hid uuid;
    code text;
    rid uuid;
begin
    if exists (select 1 from public.roommates where profile_id = auth.uid() and left_at is null) then
        raise exception 'already_in_household';
    end if;
    loop
        code := upper(left(regexp_replace(p_name, '[^A-Za-z]', '', 'g') || 'XXX', 3)) || '-' || lpad((floor(random() * 9000) + 1000)::text, 4, '0');
        exit when not exists (select 1 from public.households where invite_code = code);
    end loop;
    insert into public.households (name, invite_code) values (p_name, code) returning id into hid;
    insert into public.roommates (household_id, profile_id, color_hex) values (hid, auth.uid(), p_color) returning id into rid;
    -- A small starter wheel.
    with s as (
        insert into public.slices (household_id, name, position)
        values (hid, 'Kitchen', 0), (hid, 'Bathroom', 1)
        returning id, position
    )
    insert into public.wheel_chores (household_id, slice_id, title, symbol)
    select hid, s.id,
           case s.position when 0 then 'Wipe the counters' else 'Clean the bathroom' end,
           case s.position when 0 then 'hands.and.sparkles' else 'bathtub.fill' end
    from s;
    return hid;
end;
$$;

create function public.join_household(p_code text, p_color text) returns uuid
language plpgsql security definer set search_path = public as $$
declare hid uuid;
begin
    select id into hid from public.households where invite_code = upper(replace(p_code, ' ', ''));
    if hid is null then raise exception 'no_such_household'; end if;
    if exists (select 1 from public.roommates where profile_id = auth.uid() and left_at is null) then
        raise exception 'already_in_household';
    end if;
    if (select count(*) from public.roommates where household_id = hid and left_at is null) >= 6 then
        raise exception 'household_full';
    end if;
    if exists (select 1 from public.roommates where household_id = hid and left_at is null and upper(color_hex) = upper(p_color)) then
        raise exception 'color_taken';
    end if;
    insert into public.roommates (household_id, profile_id, color_hex) values (hid, auth.uid(), p_color);
    return hid;
end;
$$;

create function public.leave_household(p_household uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := public.my_roommate_id(p_household);
begin
    if me is null then raise exception 'not_a_member'; end if;
    update public.roommates set left_at = now() where id = me;
    update public.chores set owner_id = null where owner_id = me and not is_done and not is_private;
    delete from public.chores where creator_id = me and is_private;
    delete from public.reservations where roommate_id = me and start_at > now() and repeat = 'none';
    update public.reservations set repeat_until = current_date - 1 where roommate_id = me and repeat <> 'none';
    update public.events set creator_id = null where creator_id = me;
    if not exists (select 1 from public.roommates where household_id = p_household and left_at is null) then
        delete from public.households where id = p_household;
    end if;
end;
$$;

-- Applies an open wheel change once every current roommate has said yes.
create function public.settle_wheel_change(p_change uuid) returns text
language plpgsql security definer set search_path = public as $$
declare
    c public.wheel_changes;
    missing int;
begin
    select * into c from public.wheel_changes where id = p_change for update;
    if c.status <> 'open' then return c.status; end if;
    if now() > c.expires_at then
        update public.wheel_changes set status = 'expired' where id = p_change;
        return 'expired';
    end if;
    if exists (select 1 from public.votes where wheel_change_id = p_change and not approve) then
        update public.wheel_changes set status = 'rejected' where id = p_change;
        return 'rejected';
    end if;
    select count(*) into missing from public.roommates r
    where r.household_id = c.household_id and r.left_at is null
      and not exists (select 1 from public.votes v where v.wheel_change_id = p_change and v.roommate_id = r.id and v.approve);
    if missing > 0 then return 'open'; end if;
    if c.kind = 'add' then
        insert into public.wheel_chores (household_id, slice_id, title, symbol)
        values (c.household_id, c.slice_id, c.new_title, coalesce(c.new_symbol, 'sparkles'));
    elsif c.kind = 'remove' then
        delete from public.wheel_chores where id = c.wheel_chore_id;
    elsif c.kind = 'frequency' then
        update public.households set wheel_frequency = c.new_frequency, wheel_start_date = current_date where id = c.household_id;
    end if;
    update public.wheel_changes set status = 'applied' where id = p_change;
    return 'applied';
end;
$$;

create function public.propose_wheel_change(
    p_household uuid, p_kind text, p_slice uuid default null, p_wheel_chore uuid default null,
    p_title text default null, p_symbol text default null, p_frequency text default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
    me uuid := public.my_roommate_id(p_household);
    cid uuid;
begin
    if me is null then raise exception 'not_a_member'; end if;
    insert into public.wheel_changes (household_id, kind, slice_id, wheel_chore_id, new_title, new_symbol, new_frequency, proposer_id)
    values (p_household, p_kind, p_slice, p_wheel_chore, p_title, p_symbol, p_frequency, me)
    returning id into cid;
    -- The proposer counts as yes.
    insert into public.votes (household_id, wheel_change_id, roommate_id, approve) values (p_household, cid, me, true);
    perform public.settle_wheel_change(cid);
    return cid;
end;
$$;

create function public.cast_vote(p_change uuid, p_approve boolean) returns text
language plpgsql security definer set search_path = public as $$
declare
    hid uuid;
    me uuid;
begin
    select household_id into hid from public.wheel_changes where id = p_change;
    me := public.my_roommate_id(hid);
    if me is null then raise exception 'not_a_member'; end if;
    insert into public.votes (household_id, wheel_change_id, roommate_id, approve)
    values (hid, p_change, me, p_approve)
    on conflict (wheel_change_id, roommate_id) do update set approve = excluded.approve;
    return public.settle_wheel_change(p_change);
end;
$$;

-- Files an anonymous complaint, or adds a +1 if one is already open for that chore.
create function public.file_complaint(p_household uuid, p_chore uuid, p_wheel_chore uuid, p_text text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
    me uuid := public.my_roommate_id(p_household);
    existing uuid;
    cid uuid;
begin
    if me is null then raise exception 'not_a_member'; end if;
    select id into existing from public.complaints
    where household_id = p_household and not is_resolved
      and chore_id is not distinct from p_chore and wheel_chore_id is not distinct from p_wheel_chore;
    if existing is not null then
        update public.complaints set plus_ones = plus_ones + 1 where id = existing;
        return existing;
    end if;
    insert into public.complaints (household_id, chore_id, wheel_chore_id, text)
    values (p_household, p_chore, p_wheel_chore, p_text) returning id into cid;
    insert into public.complaint_authors (complaint_id, roommate_id) values (cid, me);
    return cid;
end;
$$;

create function public.withdraw_complaint(p_complaint uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
    if not exists (
        select 1 from public.complaint_authors a
        join public.roommates r on r.id = a.roommate_id
        where a.complaint_id = p_complaint and r.profile_id = auth.uid()
    ) then
        raise exception 'not_the_author';
    end if;
    delete from public.complaints where id = p_complaint;
end;
$$;

-- Only signed-in users may call these.
revoke execute on all functions in schema public from anon;
grant execute on function public.ensure_profile, public.create_household, public.join_household,
    public.leave_household, public.propose_wheel_change, public.cast_vote,
    public.file_complaint, public.withdraw_complaint to authenticated;
