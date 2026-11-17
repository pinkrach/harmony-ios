# Harmony — Data Design (HW 8)

The web prototype has no real data layer. Every screen ships its own hard-coded sample data
(`data.ts`, `chores.tsx`, `payments.tsx`, `groceries.tsx`, `rotation.ts`, `events.ts`, `Calendar.tsx`)
and saves changes to `sessionStorage`, which is cleared when the tab closes. Roommates are a fixed array, the household is
hard-coded as "Casa Girasol" with code `GIR-4821`, and every record points at people with
plain strings such as `'you'` or `'sofi'`.

The SwiftUI app replaces that with one connected model stored in **Supabase** (Postgres + Auth). Each roommate logs in on
their own phone, and every phone reads and writes the same tables. The app is **online only**: with no connection it shows
"You're offline" and blocks edits. [ADR 0001](adr/0001-supabase-backend.md) explains why this isn't SwiftData. Names follow
the glossary in [`CONTEXT.md`](../CONTEXT.md).

## Entities

Every table also has an `id` (UUID). Every table except `Profile` belongs to a `Household`, directly or through its parent.

### People and places

| Entity | What it is | Key fields | Relationships |
|---|---|---|---|
| **Profile** | A person's own details, which move with them between households | `name`, `initials`, `notifyChores`, `notifyCalendar`, `notifyMoney` | 1:1 with a Supabase Auth user. Has many Roommates over time, at most one current |
| **Household** | One shared apartment | `name`, `inviteCode` (unique, never changes), `wheelFrequency`, `wheelStartDate` | has 1–6 current Roommates and owns everything below |
| **Roommate** | A person's place in one household | `colorHex`, `isHome`, `joinedAt`, `leftAt?` | profile → Profile, household → Household. A **former roommate** has `leftAt` set |

### Chores

| Entity | What it is | Key fields | Relationships |
|---|---|---|---|
| **Chore** | A one-off job with a due date | `title`, `symbol`, `room`, `dueAt`, `hasDueTime`, `isDone`, `doneAt?`, `isPrivate` | creator → Roommate, owner → Roommate? (empty after the owner leaves) |
| **Slice** | A group of wheel chores one roommate owns for a turn | `name`, `position` | has many WheelChores. Its owner is computed, not stored |
| **WheelChore** | A recurring job in a slice | `title`, `symbol` | slice → Slice |
| **WheelCheckOff** | A wheel chore checked off for one turn | `turnIndex`, `checkedAt` | wheelChore → WheelChore, roommate → Roommate. Unique per (wheelChore, turnIndex) |
| **WheelChange** | A suggested edit to the wheel | `kind`, `status`, `newTitle?`, `newEmoji?`, `newFrequency?`, `createdAt`, `expiresAt` | proposer → Roommate, slice → Slice?, wheelChore → WheelChore?, has many Votes |
| **Vote** | One roommate's yes or no on a wheel change | `approve: Bool` | voter → Roommate, wheelChange → WheelChange. Unique per (voter, wheelChange) |
| **Complaint** | An anonymous note that a shared chore or wheel chore was missed | `text`, `createdAt`, `isResolved`, `plusOnes` | chore → Chore? **or** wheelChore → WheelChore? (exactly one) |
| **ComplaintAuthor** | Who wrote a complaint, kept apart so nobody else can read it | none | complaint → Complaint (1:1), author → Roommate |

### Money

| Entity | What it is | Key fields | Relationships |
|---|---|---|---|
| **Bill** | An expense one roommate paid up front | `title`, `kind`, `amount`, `dueDate` | payer → Roommate, has many Shares |
| **Share** | One roommate's part of a bill | `amount`, `isSettled`, `settledAt?` | roommate → Roommate, bill → Bill. The payer's own share starts settled |

### Supplies

| Entity | What it is | Key fields | Relationships |
|---|---|---|---|
| **Supply** | Something the household needs to restock | `name`, `isBought`, `boughtAt?`, `createdAt` | buyer → Roommate? |

### Calendar

| Entity | What it is | Key fields | Relationships |
|---|---|---|---|
| **Event** | A plan on the shared calendar | `title`, `start`, `end`, `colorHex`, `repeat`, `repeatUntil?` | creator → Roommate? (empty after the creator leaves), has many Invites, 0..1 Reservation, 0..1 open TimeChange |
| **Invite** | A roommate asked to an event | `rsvp` | roommate → Roommate, event → Event |
| **TimeChange** | A request to move an event | `proposedStart`, `proposedEnd`, `message?`, `status` | requester → Roommate, event → Event |
| **Reservation** | A roommate's claim on a room for a span of time | `room`, `start`, `end`, `repeat`, `repeatUntil?` | roommate → Roommate, event → Event? (when an event reserves the room) |
| **Takeover** | A request to hand over a reservation | `message?`, `status` | requester → Roommate, reservation → Reservation |

### Enums

- `Room`: kitchen, livingRoom, bathroom, other
- `WheelFrequency`: daily, weekly, monthly, quarterly, never
- `WheelChangeKind`: addChore, removeChore, frequency
- `WheelChangeStatus`: open, applied, rejected, expired
- `BillKind`: wifi, power, water, rent, gas, other
- `Repeat`: none, daily, weekdays, weekends, weekly
- `RSVP`: pending, yes, no
- `RequestStatus`: open, accepted, declined (for TimeChange and Takeover)

### Derived, not stored

- **Turn index**: how many turns have passed since `wheelStartDate` at `wheelFrequency`.
- **Owner of a slice**: `(position + turnIndex) % currentRoommateCount`, over current roommates in join order.
- **Home health and zone** (Needs love / Getting there / Thriving): from late shared chores, wheel chores with no check-off at the end of the last turn, and overdue unsettled shares. Supplies and private chores don't count.
- **Pip's mood and phrase**: from the zone.
- **"You owe" and "Owed to you"**: summed from unsettled Shares.
- **Is a chore late**: `!isDone && dueAt < now`.

## Rules the database enforces

- **Row-level security**: a roommate can only read their own household's rows.
- **Private chores**: only the creator can read a chore with `isPrivate`, and the creator must also be the owner.
- **ComplaintAuthor**: only the author's own account can read the row. Other roommates can't fetch it, even through the API.
- **Reservations**: two reservations for the same room can't overlap (checked across repeats before saving).
- **One open request at a time**: at most one open TimeChange per event and one open Takeover per reservation.
- **One open complaint per chore**: a second complaint adds to `plusOnes` instead.
- **Roommate colors**: unique among a household's current roommates.
- **Household size**: at most 6 current roommates.
- **One household at a time**: a profile has at most one current roommate.

## Diagram

```mermaid
classDiagram
  direction LR

  class Profile {
    name: String
    initials: String
    notifyChores: Bool
    notifyCalendar: Bool
    notifyMoney: Bool
  }
  class Household {
    name: String
    inviteCode: String
    wheelFrequency: WheelFrequency
    wheelStartDate: Date
  }
  class Roommate {
    colorHex: String
    isHome: Bool
    joinedAt: Date
    leftAt: Date?
  }
  class Chore {
    title: String
    symbol: String
    room: Room
    dueAt: Date
    hasDueTime: Bool
    isDone: Bool
    doneAt: Date?
    isPrivate: Bool
  }
  class Slice {
    name: String
    position: Int
  }
  class WheelChore {
    title: String
    symbol: String
  }
  class WheelCheckOff {
    turnIndex: Int
    checkedAt: Date
  }
  class WheelChange {
    kind: WheelChangeKind
    status: WheelChangeStatus
    newTitle: String?
    newEmoji: String?
    newFrequency: WheelFrequency?
    createdAt: Date
    expiresAt: Date
  }
  class Vote {
    approve: Bool
  }
  class Complaint {
    text: String
    createdAt: Date
    isResolved: Bool
    plusOnes: Int
  }
  class ComplaintAuthor
  class Bill {
    title: String
    kind: BillKind
    amount: Decimal
    dueDate: Date
  }
  class Share {
    amount: Decimal
    isSettled: Bool
    settledAt: Date?
  }
  class Supply {
    name: String
    isBought: Bool
    boughtAt: Date?
    createdAt: Date
  }
  class Event {
    title: String
    start: Date
    end: Date
    colorHex: String
    repeat: Repeat
    repeatUntil: Date?
  }
  class Invite {
    rsvp: RSVP
  }
  class TimeChange {
    proposedStart: Date
    proposedEnd: Date
    message: String?
    status: RequestStatus
  }
  class Reservation {
    room: Room
    start: Date
    end: Date
    repeat: Repeat
    repeatUntil: Date?
  }
  class Takeover {
    message: String?
    status: RequestStatus
  }

  Profile "1" --> "*" Roommate : over time, max 1 current
  Household "1" *-- "1..6" Roommate : current
  Household "1" *-- "*" Chore
  Household "1" *-- "*" Slice
  Household "1" *-- "*" WheelChange
  Household "1" *-- "*" Complaint
  Household "1" *-- "*" Bill
  Household "1" *-- "*" Supply
  Household "1" *-- "*" Event
  Household "1" *-- "*" Reservation

  Chore "*" --> "1" Roommate : creator
  Chore "*" --> "0..1" Roommate : owner
  Slice "1" *-- "*" WheelChore
  WheelChore "1" *-- "*" WheelCheckOff
  WheelCheckOff "*" --> "1" Roommate
  WheelChange "*" --> "1" Roommate : proposer
  WheelChange "*" --> "0..1" Slice
  WheelChange "*" --> "0..1" WheelChore
  WheelChange "1" *-- "*" Vote
  Vote "*" --> "1" Roommate : voter
  Complaint "*" --> "0..1" Chore
  Complaint "*" --> "0..1" WheelChore
  Complaint "1" *-- "1" ComplaintAuthor
  ComplaintAuthor "*" --> "1" Roommate : author (only they can read)
  Bill "*" --> "1" Roommate : payer
  Bill "1" *-- "1..*" Share
  Share "*" --> "1" Roommate
  Supply "*" --> "0..1" Roommate : buyer
  Event "*" --> "0..1" Roommate : creator
  Event "1" *-- "*" Invite
  Invite "*" --> "1" Roommate
  Event "1" *-- "*" TimeChange
  TimeChange "*" --> "1" Roommate : requester
  Event "1" --> "0..1" Reservation : reserves room
  Reservation "*" --> "1" Roommate
  Reservation "1" *-- "*" Takeover
  Takeover "*" --> "1" Roommate : requester
```

## Changes from the web prototype

1. **People are records, not strings.** `who: 'sofi'` becomes a link to a `Roommate`. A person's name and initials live on their `Profile`, which stays with them when they move to another household.
2. **Household becomes a real entity** with one permanent invite code. It owns everything else, so deleting it (when the last roommate leaves) removes its data too.
3. **Leaving keeps the history.** A roommate who leaves gets `leftAt` instead of being deleted. Their open chores become unassigned, their future reservations are deleted, their shares stay, and their name still shows on past records.
4. **Dates are `Date`.** The prototype mixes `"2026-11-13"` strings, `"20:00"` strings and decimal hours (`7.5` = 7:30). One timestamp type replaces all three.
5. **Bills get one `Share` per roommate.** The prototype keeps `split: string[]` and `paid: string[]` side by side. One row per person, each with its own `isSettled`, keeps the two from drifting apart and allows uneven splits later.
6. **The wheel's `Pack` becomes a `Slice`, and its chores become `WheelChore`s.** The owner stays computed. A `WheelCheckOff` records who did each wheel chore in which turn, so home health can spot missed ones.
7. **Wheel changes have a status and an expiry.** They need every current roommate's yes. The proposer counts as yes, one no rejects the change, and it expires after 7 days.
8. **Reservations are separate from events.** The prototype stores them as events titled "Living room reserved" with `bath-` ids. Now an event can reserve a room, but the reservation is its own row so overlap can be checked.
9. **The prototype's `proposal` and `swap` become two requests.** A `TimeChange` changes *when* an event happens, and a `Takeover` changes *who* holds a reservation.
10. **Complaint authors are really hidden.** The author lives in `ComplaintAuthor`, which row-level security lets only the author read.
11. **Chores on the calendar stay chores.** The calendar displays them but never copies them into events.

## Out of scope for now

- Offline use and a local SwiftData cache (see ADR 0001)
- Turning a bought supply into a bill
- Uneven bill splits in the UI (the model already supports them)
