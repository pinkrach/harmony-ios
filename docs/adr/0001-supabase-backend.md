---
status: accepted
---

# Supabase backend, online only, no SwiftData

Roommates log in on their own phones and share one household, so the data has to sync between different people's accounts. SwiftData's CloudKit sync only reaches each person's private iCloud database on iOS 27. It can't share records between Apple IDs ([CloudKitDatabase](https://developer.apple.com/documentation/swiftdata/modelconfiguration/cloudkitdatabase-swift.struct) only offers `.automatic`, `.none` and `.private`). So SwiftData alone was never an option. We chose Supabase (Postgres + Auth), because it's the backend the team already knows, and the app reads and writes it directly with no local cache: when the phone is offline the app says so and blocks edits.

## Considered options

- **CloudKit sharing (Core Data or raw CloudKit).** It needs the paid Apple Developer Program, joining happens through iCloud share links instead of our invite codes, and it's the hardest option to debug in the simulator.
- **Firebase (Firestore + Auth).** It has the best offline story (a built-in cache with queued writes), but nobody on the team had used it, and we had only a few weeks to build seven areas.
- **Supabase with a SwiftData cache.** It would work offline, but we'd have to write the sync and conflict handling ourselves. It's left as future work.

## Consequences

- The HW8 data design describes Postgres tables, not SwiftData `@Model` classes.
- Privacy rules (private chores, complaint authors) are enforced with row-level security in Postgres, not just hidden in the UI.
- Free Supabase projects pause after a week with no activity. Wake the project the day before any demo or grading.
