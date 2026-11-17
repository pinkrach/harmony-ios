# Harmony — Project 2 Spec (native iOS)

Written from the grill-with-docs session on 2026-11-13. Words in **bold** are defined in [`CONTEXT.md`](../CONTEXT.md). The data model is in [`hw8-data-design.md`](hw8-data-design.md), and the backend decision is in [ADR 0001](adr/0001-supabase-backend.md).

## Problem

College roommates sharing an apartment (3–5 people) argue about chores, communal supplies, shared bills and who gets the bathroom when. Nobody has a shared, trusted record of what needs doing and who did it. Harmony is that record: one household that every roommate sees on their own phone.

## Goals

- Every roommate logs in on their own iPhone and sees the same household, kept in sync.
- It's obvious what needs doing, who owns it and how the household is doing overall.
- Friction is raised without drama: decisions are made by vote, complaints are anonymous.

## Non-goals (this project)

- Working offline (the app is online only; see ADR 0001)
- Android or web clients
- Paying each other inside the app (settling happens on Venmo, cash and so on; Harmony only records it)
- Turning a bought **supply** into a **bill**

## Platform

- SwiftUI app for iOS 27, built in Xcode 27.
- Supabase: email and password sign-in through Supabase Auth, data in Postgres, privacy enforced with row-level security.
- Online only. Without a connection, every screen shows "You're offline" and editing is disabled.

## Priorities

| Priority | Area |
|---|---|
| P1 | Accounts and households, Home, Chores, Chore wheel (with wheel changes), Calendar, Complaints |
| P2 | Bills, Supplies |

P2 areas ship if time allows. The data model includes them either way.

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

- Create a **chore** with a title, emoji, room, due date and optional time, and an owner.
- A chore is shared by default. A **private chore** can be seen only by the roommate who created it, and its owner is always that roommate.
- Mark a chore done. A shared chore past its due date and not done is **late**.
- Views:
  - mine
  - everyone's shared chores
  - weekly and monthly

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

### 6. Complaints

- File a **complaint** about a missed shared chore or wheel chore. It's anonymous.
- Nobody but the author can find out who wrote it. The database itself hides the author, not just the UI.
- The author can withdraw it. Anyone can mark it resolved.
- Only one open complaint per chore. Filing another one adds a +1.

### 7. Bills (P2)

- Add a **bill**: title, kind (Wi‑Fi, power, water, rent, gas, other), amount, due date and **payer**.
- It's split evenly between the chosen roommates into **shares**, including the payer's own, which starts **settled**.
- Either the roommate who owes or the payer can mark a share settled. Anyone can for a former roommate.
- Shows "You owe" and "Owed to you" totals. An unsettled share past the due date is overdue.

### 8. Supplies (P2)

- Add a **supply** (anything shared, food included). It starts **needed**.
- A **buyer** can be picked ahead of time or left empty.
- Tapping "I bought it" marks it **bought** and makes you the buyer. It moves to the history.
- Running out again means adding a new supply.

## Acceptance checks

1. Two simulators logged in as different roommates see the same household after refreshing.
2. A roommate can't see another roommate's private chore, even through a direct API call.
3. A complaint's author can't be read by any other roommate's account.
4. Saving an overlapping reservation for the same room fails with a message.
5. A wheel change applies only after every current roommate votes yes, and dies on the first no.
6. With the network off, the app shows "You're offline" and nothing can be edited.
7. A 7th person entering the invite code is refused.

## Assumptions to confirm while building

- Screens refresh on open and with pull-to-refresh. Live updates through Supabase Realtime are a stretch goal.
- Notifications are settings on the profile only. Sending push notifications is a stretch goal.
