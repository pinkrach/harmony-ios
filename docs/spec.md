# Harmony — Project 2 Spec (native iOS)

Written from the grill-with-docs session on 2026-11-13 (grill-with-docs, then to-spec) and updated as it was built. Words in **bold** are defined in [`CONTEXT.md`](../CONTEXT.md). The data model is in [`hw8-data-design.md`](hw8-data-design.md), and the backend decision is in [ADR 0001](adr/0001-supabase-backend.md).

## Summary

Harmony is an iPhone and iPad app for college roommates who share an apartment. Each roommate signs in on their own phone and sees one shared **household**: chores and a rotating chore wheel, a calendar with room reservations, shared bills, supplies to restock, and anonymous complaints. Every part has full create, read, update and delete flows. Data lives in **Supabase** (hosted Postgres and Auth) at https://httsdqxypxbjwaunxzds.supabase.co, and privacy rules are enforced in the database itself.

## Problem

College roommates sharing an apartment (3–5 people) argue about chores, communal supplies, shared bills and who gets the bathroom when. Nobody has a shared, trusted record of what needs doing and who did it. Harmony is that record: one household that every roommate sees on their own phone.

## Users

College students living with 2–5 roommates in a shared apartment or house. Everyone in the app is a **roommate** of one household, and the same person plays different roles depending on what they're doing:

| Role | Who | What they can do that others can't |
|---|---|---|
| **Roommate** | Anyone in the household | Everything below, on shared data |
| Chore creator | Whoever added a chore | Edit or delete it, and make it **private** (only they see it) |
| **Payer** | Whoever paid a bill up front | Settle anyone's **share** of that bill |
| **Buyer** | Whoever buys a supply | Gets credit for it in the history |
| Event creator | Whoever made an event | Edit or delete it, and accept or decline **time changes** |
| Reservation holder | Whoever reserved a room | Cancel it, and accept or decline **takeovers** |
| Complaint author | Whoever filed a complaint | Withdraw it (nobody else can tell who wrote it) |
| **Former roommate** | Someone who left | Still shown on past records; others can settle their shares |

## Goals

- Every roommate logs in on their own iPhone and sees the same household, kept in sync.
- It's obvious what needs doing, who owns it and how the household is doing overall.
- Friction is raised without drama: decisions are made by vote, complaints are anonymous.

## Non-goals (this project)

- Working offline (the app is online only; see ADR 0001)
- Android or web clients
- Paying each other inside the app (settling happens on Venmo, cash and so on; Harmony only records it)
- Turning a bought **supply** into a **bill**

## Platform and hosting

- **App:** SwiftUI for iPhone and iPad, iOS 27, built in Xcode 27.
- **Hosting: Supabase** (hosted Postgres + Supabase Auth), project https://httsdqxypxbjwaunxzds.supabase.co.
  - Email and password sign-in through Supabase Auth.
  - Every table has row-level security, so privacy rules (private chores, anonymous complaint authors) hold even against a direct API call.
  - Rules that span several rows (joining, the 6-roommate limit, wheel votes, complaint +1s, overlapping reservations) run as database functions and triggers.
- **Why Supabase:** roommates share one household across different people's phones, and SwiftData's iCloud sync can't share data between Apple IDs. Supabase gives a hosted, shared database with real accounts, it's the backend the team already knew, and its row-level security lets the database enforce privacy. Full reasoning in [ADR 0001](adr/0001-supabase-backend.md).
- **Online only.** Without a connection, screens show "You're offline" and editing is paused.

## Scope

All eight areas below are built: accounts and households, Home, chores, the chore wheel, the calendar, complaints, bills and supplies.

## Entities

The main data, as stored in Supabase. Fields and relationships are in [`hw8-data-design.md`](hw8-data-design.md).

| Entity | What it is |
|---|---|
| **Profile** | A person's name and initials, kept across households |
| **Household** | One apartment, with a permanent invite code and the wheel's rhythm |
| **Roommate** | A person's place in a household (color, home or away, when they joined or left) |
| **Chore** | A one-off job with a due date and an owner; can be private |
| **Slice** and **wheel chore** | The chore wheel: groups of recurring jobs that rotate between roommates each turn |
| **Wheel check-off** | A wheel chore done for one turn, and by whom |
| **Wheel change** and **vote** | A suggested change to the wheel, and each roommate's yes or no |
| **Complaint** | An anonymous note that a chore was missed (its author is stored separately and hidden) |
| **Bill** and **share** | An expense one roommate paid, split into each roommate's part |
| **Supply** | Something to restock, and who bought it |
| **Event**, **invite**, **time change** | Plans on the calendar, who's invited, and requests to move them |
| **Reservation** and **takeover** | A claim on a room for a time, and requests to hand it over |

## CRUD flows

How each main entity is created, read, updated and deleted in the app. Every change is saved to Supabase and appears for the other roommates on their next refresh.

| Entity | Create | Read | Update | Delete |
|---|---|---|---|---|
| **Household** | Onboarding → Create a household | Home | Join with the invite code; roommates update who's home | Leave household; it's deleted when the last roommate leaves |
| **Chore** | Chores → New chore (or Calendar → +) | Chores (mine / everyone's), Calendar, Home progress | Tap your chore → edit details; tick it done | Long-press → Delete |
| **Wheel chore** | Chores → Wheel → Suggest a change → Add (applies when everyone votes yes) | Chores → wheel card and Wheel screen | Check off for this turn; change how often the wheel turns (by vote) | Suggest a change → Remove (by vote) |
| **Event** | Calendar → + → New event | Calendar timeline and event details | Creator: Event details → Edit event (title, time, color, repeat; a reserved room moves with it). Others: RSVP, or ask to move it | Event details → Delete event (creator) |
| **Reservation** | Calendar → + → Reserve a room | Calendar timeline | Ask for it (takeover); holder hands it over | Reservation details → Cancel reservation |
| **Bill** | Bills → Add bill | Bills (You owe / Owed to you / Settled) | Payer: ⋯ → Edit bill (title, kind, amount, due date; a new amount is split again, locked once someone else has paid). Anyone owed or owing: mark a share settled | Payer: ⋯ → Delete bill (its shares go with it) |
| **Supply** | Supplies → Add supply, or a quick-add chip | Supplies list and Bought history | Tap it → rename or change who’s getting it; I bought it | Long-press → Remove, or Edit → Remove from the list |
| **Complaint** | Chores → Complaint | Home banner → Complaints | Mark it taken care of | Withdraw (author only) |
| **Profile** | Sign up | Profile (avatar, top right) | Tap your name to change it; notification settings save as you switch them | Leave household; sign out |

## Features

### 1. Accounts and households

- A person signs up with email and password and sets up their **profile**: name, initials and notification settings.
- With no household yet, they can **create a household** or **join** one by entering its **invite code**.
- Each household has one permanent invite code.
- A household holds at most 6 current **roommates**. Joining a full household shows an error.
- On joining, a roommate picks a color that no current roommate in that household has.
- A person is a roommate of at most one household at a time.
- **Leaving a household:**
  - their open **chores** become unassigned, and the household is asked to pick them up
  - the **chore wheel** reshuffles on the next **turn**, not mid-turn
  - their **shares** stay as they are; they still owe and are still owed
  - their future **reservations** are deleted
  - **events** they created stay, with no creator
  - they become a **former roommate**, whose name still appears on past records
- When the last roommate leaves, the household is deleted.

### 2. Home

- Shows the household name, the roommates (with who is home) and **Pip**.
- Shows **home health** as a **zone**: Needs love, Getting there or Thriving.
- Home health counts:
  - late shared chores
  - wheel chores still unchecked at the end of the last turn
  - overdue unsettled shares
- Private chores and supplies don't count.
- Pip's mood and phrase follow the zone.
- Shows open wheel changes waiting for my vote.

### 3. Chores

- Create a **chore** with a title, icon, room, due date and optional time, and an owner.
- A chore is shared by default. A **private chore** can be seen only by the roommate who created it, and its owner is always that roommate.
- Mark a chore done. A shared chore past its due date and not done is **late**.
- The roommate who created a chore can edit its details or delete it.
- Views:
  - mine, grouped by room
  - everyone's shared chores
  - by day on the calendar

### 4. Chore wheel

- The wheel has **slices** (for example Kitchen or Bathroom), each a group of **wheel chores**.
- On every **turn** (daily, weekly, monthly or quarterly), each slice moves to the next roommate.
- The owner of a slice is computed, never assigned by hand.
- The slice's owner checks off each wheel chore **once per turn**. Every check-off is recorded with who did it and which turn it was.
- Any roommate can propose a **wheel change**:
  - add a wheel chore to a slice
  - remove a wheel chore
  - change how often the wheel turns
- Wheel change rules:
  - every current roommate must **vote** yes, and the proposer counts as yes
  - a single no rejects it
  - it expires after 7 days without all votes
  - if a roommate leaves mid-vote, only the remaining roommates count

### 5. Calendar

- Shows **events**, **reservations** and chores (chores are only displayed, never stored as events).
- **Events:**
  - Create one with a title, time, color and optional repeat (daily, weekdays, weekends, weekly) with an end date.
  - Invite roommates. Each **invite** gets an **RSVP**: pending, yes or no.
  - Events can overlap each other.
- **Reservations:**
  - Reserve a **room** (bathroom, kitchen, living room, other) for a time, optionally repeating.
  - Two reservations for the same room can never overlap. The app shows the existing one and blocks saving.
  - An event can also reserve a room. It's blocked like any other reservation.
- **Time change**: ask an event's creator to move it to a new time. They accept or decline.
- **Takeover**: ask a roommate for their reservation. If they accept, it becomes yours at the same time.
- At most one open time change per event, and one open takeover per reservation.
- An event's creator can edit its title, time, color and repeat. If it reserves a room, the reservation moves with it and is blocked if that would overlap someone else's.

### 6. Complaints

- File a **complaint** about a missed shared chore or wheel chore. It's anonymous.
- Nobody but the author can find out who wrote it. The database itself hides the author, not just the UI.
- The author can withdraw it. Anyone can mark it resolved.
- Only one open complaint per chore. Filing another one adds a +1.

### 7. Bills

- Add a **bill**: title, kind (Wi‑Fi, power, water, rent, gas, other), amount, due date and **payer**.
- It's split evenly between the chosen roommates into **shares**, including the payer's own, which starts **settled**.
- Either the roommate who owes or the payer can mark a share settled. Anyone can for a former roommate.
- Shows "You owe" and "Owed to you" totals. An unsettled share past the due date is overdue.
- The payer can edit a bill's title, kind, amount and due date, or delete it. A new amount is split again between the same roommates; it can't change once someone other than the payer has settled.

### 8. Supplies

- Add a **supply** (anything shared, food included). It starts **needed**.
- A **buyer** can be picked ahead of time or left empty.
- Tapping "I bought it" marks it **bought** and makes you the buyer. It moves to the history.
- Any roommate can rename a supply or change who's getting it, or remove it from the list.
- Running out again means adding a new supply.

## Acceptance checks

1. Two simulators logged in as different roommates see the same household after refreshing.
2. A roommate can't see another roommate's private chore, even through a direct API call.
3. A complaint's author can't be read by any other roommate's account.
4. Saving an overlapping reservation for the same room fails with a message.
5. A wheel change applies only after every current roommate votes yes, and dies on the first no.
6. With the network off, the app shows "You're offline" and nothing can be edited.
7. A 7th person entering the invite code is refused.

## Decided while building

- Screens refresh when the app opens or comes back to the front, after every change, and with pull-to-refresh. Live updates through Supabase Realtime are future work.
- Notifications are settings on the profile only. Sending push notifications is future work.
