# Harmony

A shared iPhone and iPad app for college roommates to divide chores, plan around each other, split bills and keep the apartment running without drama. Built for Project 2 (Option 2: your own app with full CRUD and hosting).

- **Spec:** [`docs/spec.md`](docs/spec.md) (problem, users, features, acceptance checks)
- **Data design:** [`docs/hw8-data-design.md`](docs/hw8-data-design.md) (entities and relationships)
- **Glossary:** [`CONTEXT.md`](CONTEXT.md)
- **Why this stack:** [`docs/adr/0001-supabase-backend.md`](docs/adr/0001-supabase-backend.md)

## Stack and hosting

| Part | Choice |
|---|---|
| App | SwiftUI, iOS 27, Xcode 27 |
| Hosting | **Supabase** (hosted Postgres + Supabase Auth) |
| Privacy | Row-level security in Postgres (private chores and anonymous complaint authors are hidden by the database, not just the UI) |

**Deploy URL (Supabase project):** https://httsdqxypxbjwaunxzds.supabase.co

The app talks to Supabase directly. Every roommate signs in on their own phone and reads and writes the same hosted database.

## CRUD on the main entities

| Entity | Create | Read | Update | Delete |
|---|---|---|---|---|
| Household | Create household | Home screen | Join with invite code, leave | Deleted when the last roommate leaves |
| Chore | New chore | Chores tab (mine, everyone's) and calendar | Tap your chore to edit it, or mark it done | Long-press → Delete |
| Event / reservation | Calendar → New | Calendar tab | Creator edits the event; others RSVP, ask for a time change or a takeover | Delete |
| Bill | Bills → Add | Bills tab, "You owe" / "Owed to you" | Payer edits title, amount, due date; settle a share | Payer deletes it (⋯ → Delete bill) |
| Supply | Supplies → Add | Supplies tab and history | Tap to rename or change the buyer; "I bought it" | Delete |
| Complaint | File complaint | Home and chores | Resolve | Withdraw |
| Profile | Sign up | Profile screen | Change your name and notification settings | Leave household, sign out |

## Run it locally

1. Install **Xcode 27** with the **iOS 27 simulator** (Xcode → Settings → Components).
2. Clone this repo and open `Harmony-ios/Harmony-ios.xcodeproj` (the project file, not the folder).
3. Copy `Secrets.example.plist` to `Harmony-ios/Harmony-ios/Secrets.plist` and fill in the two values (see below).
4. Pick the **Harmony-ios** scheme and an iPhone or iPad simulator, then press **⌘R**.
5. Sign up with any email and password, then create a household or join one with its invite code.

To see syncing, run two simulators (or a simulator and a phone), sign up as two different people, and join the same household. Changes on one appear on the other after pull-to-refresh.

Without a `Secrets.plist`, the app still runs, but on built-in sample data with nothing saved.

### Running on a real iPhone

Select the **Harmony-ios** target → **Signing & Capabilities**, check **Automatically manage signing** and choose your Apple ID as the **Team** (a free Apple ID works). Connect the phone, pick it as the run destination and press ⌘R.

## Secrets and environment

`Secrets.plist` is gitignored. Never commit real keys.

| Key | Where to find it |
|---|---|
| `SupabaseURL` | Supabase dashboard → Project Settings → API → Project URL |
| `SupabasePublishableKey` | Supabase dashboard → Project Settings → API keys → publishable (anon) key |

Graders can either ask for the project's values or point the app at their own Supabase project (below).

## Setting up your own Supabase project

1. Create a project at [supabase.com](https://supabase.com).
2. In the SQL editor, run [`supabase/migrations/20261201000000_initial_schema.sql`](supabase/migrations/20261201000000_initial_schema.sql). It creates the tables, row-level security policies and database functions.
3. Under Authentication → Sign In / Providers → Email, turn off **Confirm email** so new sign-ups can log in right away.
4. Put the project URL and publishable key in `Secrets.plist`.

Free Supabase projects pause after a week with no activity. Open the dashboard to wake it before a demo or grading.

## Tests

The row-level security rules have SQL tests that run on a throwaway local Postgres (Homebrew `postgresql@16`):

```sh
./supabase/tests/run_local.sh   # every line should say PASS
```

## Project layout

```
Harmony-ios/Harmony-ios/
  App/         app entry, session (sign-in and household), tabs
  Data/        HouseholdStore, repositories (in-memory and Supabase)
  Model/       domain types and household rules
  Features/    one folder per tab: Home, Chores, Calendar, Bills, Supplies, Complaints, Profile, Onboarding
  Design/      theme, glass controls, Pip
supabase/      schema migration and rules tests
docs/          spec, data design, ADRs
```
