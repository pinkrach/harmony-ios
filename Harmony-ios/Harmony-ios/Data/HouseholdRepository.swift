import Foundation

/// Where household data comes from. Screens never talk to this directly; they go through `HouseholdStore`.
///
/// For now there's one implementation that keeps everything in memory with sample data.
/// The Supabase version (see docs/adr/0001-supabase-backend.md) will implement the same two methods.
protocol HouseholdRepository: AnyObject {
    func loadHousehold() async throws -> HouseholdSnapshot
    func perform(_ action: HouseholdAction, by roommateID: UUID) async throws
    /// True when the source of truth is elsewhere, so the store should reload after every change.
    var reloadsAfterChanges: Bool { get }
}

extension HouseholdRepository {
    var reloadsAfterChanges: Bool { false }
}

/// Keeps one household in memory. Nothing survives quitting the app.
final class InMemoryHouseholdRepository: HouseholdRepository {
    private var snapshot: HouseholdSnapshot

    init(snapshot: HouseholdSnapshot) {
        self.snapshot = snapshot
    }

    func loadHousehold() async throws -> HouseholdSnapshot {
        snapshot
    }

    func perform(_ action: HouseholdAction, by roommateID: UUID) async throws {
        try snapshot.apply(action, by: roommateID, now: .now)
    }
}
