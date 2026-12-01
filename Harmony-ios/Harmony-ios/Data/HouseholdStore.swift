import Foundation
import Observation

/// What every screen reads and writes. It holds the current snapshot,
/// applies changes right away so the UI feels instant, and passes them on to the repository.
@Observable
final class HouseholdStore {
    private(set) var snapshot: HouseholdSnapshot
    let meID: UUID
    /// Shown as an alert when the household's rules refuse a change.
    var lastError: String?

    @ObservationIgnored private let repository: HouseholdRepository
    /// Watches the network when the data lives online. Nil for sample data, which is never offline.
    let connectivity: Connectivity?

    init(snapshot: HouseholdSnapshot, meID: UUID, repository: HouseholdRepository? = nil, connectivity: Connectivity? = nil) {
        self.snapshot = snapshot
        self.meID = meID
        self.repository = repository ?? InMemoryHouseholdRepository(snapshot: snapshot)
        self.connectivity = connectivity
    }

    var isOffline: Bool { connectivity?.isOnline == false }

    /// Applies the change right away so the screen feels instant, then saves it.
    /// If the database refuses it, the error is shown and the household reloads, which undoes the change on screen.
    /// Returns false (and sets `lastError`) when the change isn't allowed here.
    @discardableResult
    func send(_ action: HouseholdAction) -> Bool {
        if isOffline {
            lastError = "You’re offline. Changes are paused until you’re back online."
            return false
        }
        do {
            try snapshot.apply(action, by: meID, now: .now)
        } catch {
            lastError = error.localizedDescription
            return false
        }
        Task {
            do {
                try await repository.perform(action, by: meID)
                if repository.reloadsAfterChanges { await refresh() }
            } catch {
                lastError = SupabaseBackend.message(for: error)
                await refresh()
            }
        }
        return true
    }

    /// Reloads everything from the repository (pull to refresh, coming back to the app, after a change).
    func refresh() async {
        guard repository.reloadsAfterChanges else { return }
        do {
            snapshot = try await repository.loadHousehold()
        } catch {
            if !isOffline { lastError = SupabaseBackend.message(for: error) }
        }
    }

    // MARK: People

    var household: Household { snapshot.household }
    var roommates: [Roommate] { snapshot.currentRoommates }
    var me: Roommate { snapshot.roommates.first { $0.id == meID }! }
    var others: [Roommate] { roommates.filter { $0.id != meID } }

    func roommate(_ id: UUID?) -> Roommate? {
        guard let id else { return nil }
        return snapshot.roommates.first { $0.id == id }
    }

    /// "You" for me, their name for everyone else.
    func name(_ id: UUID?) -> String {
        guard let id else { return "Nobody" }
        if id == meID { return "You" }
        return roommate(id)?.name ?? "A former roommate"
    }

    // MARK: Chores

    /// Private chores are only visible to the roommate who created them.
    var visibleChores: [Chore] {
        snapshot.chores.filter { !$0.isPrivate || $0.creatorID == meID }
    }

    var myChores: [Chore] { visibleChores.filter { $0.ownerID == meID } }
    var sharedChores: [Chore] { visibleChores.filter { !$0.isPrivate } }

    // MARK: Chore wheel

    var turn: Int { snapshot.turn(now: .now) }

    var turnInterval: DateInterval {
        ChoreWheel.turnInterval(index: turn, frequency: household.wheelFrequency, start: household.wheelStartDate)
    }

    func owner(of slice: Slice, turn: Int? = nil) -> Roommate? {
        ChoreWheel.owner(of: slice, turn: turn ?? self.turn, roommates: snapshot.roommates)
    }

    var mySlices: [Slice] { snapshot.slices.filter { owner(of: $0)?.id == meID } }

    func checkOff(_ wheelChore: WheelChore, turn: Int? = nil) -> WheelCheckOff? {
        let turn = turn ?? self.turn
        return snapshot.checkOffs.first { $0.wheelChoreID == wheelChore.id && $0.turnIndex == turn }
    }

    func slice(containing wheelChoreID: UUID) -> Slice? {
        snapshot.slices.first { $0.wheelChores.contains { $0.id == wheelChoreID } }
    }

    /// Your one-off chores plus your wheel chores this turn.
    var myProgress: (done: Int, total: Int) {
        let wheel = mySlices.flatMap(\.wheelChores)
        let done = myChores.filter(\.isDone).count + wheel.filter { checkOff($0) != nil }.count
        return (done, myChores.count + wheel.count)
    }

    var allMyChoresDone: Bool {
        let progress = myProgress
        return progress.total > 0 && progress.done == progress.total
    }

    /// How many turns in a row you finished your slices of the wheel, counting this turn once it's done.
    var myStreak: Int {
        func finished(_ turn: Int) -> Bool {
            snapshot.slices
                .filter { owner(of: $0, turn: turn)?.id == meID }
                .allSatisfy { slice in slice.wheelChores.allSatisfy { checkOff($0, turn: turn) != nil } }
        }
        var streak = 0
        var t = turn - 1
        while t >= 0, finished(t) {
            streak += 1
            t -= 1
        }
        let current = mySlices.flatMap(\.wheelChores)
        if !current.isEmpty, current.allSatisfy({ checkOff($0) != nil }) { streak += 1 }
        return streak
    }

    var streakUnit: String {
        switch household.wheelFrequency {
        case .daily: "day"
        case .weekly: "week"
        case .monthly: "month"
        case .quarterly: "quarter"
        }
    }

    var openWheelChanges: [WheelChange] {
        snapshot.wheelChanges.filter { $0.status == .open && $0.expiresAt > .now }
    }

    var wheelChangesAwaitingMyVote: [WheelChange] {
        openWheelChanges.filter { $0.votes[meID] == nil }
    }

    func describe(_ change: WheelChange) -> String {
        let who = change.proposerID == meID ? "You suggest" : "\(name(change.proposerID)) suggests"
        switch change.kind {
        case .addWheelChore(let sliceID, let title, _):
            let slice = snapshot.slices.first { $0.id == sliceID }?.name ?? "a"
            return "\(who) adding “\(title)” to the \(slice) slice"
        case .removeWheelChore(let id):
            let chore = snapshot.slices.flatMap(\.wheelChores).first { $0.id == id }
            return "\(who) removing “\(chore?.title ?? "a chore")” from the wheel"
        case .changeFrequency(let frequency):
            return "\(who) turning the wheel \(frequency.title.lowercased())"
        }
    }

    // MARK: Home health

    var health: HomeHealth {
        let now = Date.now
        let late = sharedChores.filter { $0.isLate(now: now) }.count
        var missed = 0
        if turn > 0 {
            for slice in snapshot.slices {
                missed += slice.wheelChores.filter { checkOff($0, turn: turn - 1) == nil }.count
            }
        }
        let overdue = snapshot.bills.reduce(0) { sum, bill in
            sum + bill.shares.filter { Money.isOverdue($0, of: bill, now: now) }.count
        }
        return HomeHealth(lateChores: late, missedWheelChores: missed, overdueShares: overdue)
    }

    // MARK: Complaints

    var openComplaints: [Complaint] { snapshot.complaints.filter { !$0.isResolved } }

    func title(of target: Complaint.Target) -> String {
        switch target {
        case .chore(let id):
            snapshot.chores.first { $0.id == id }?.title ?? "A chore"
        case .wheelChore(let id):
            snapshot.slices.flatMap(\.wheelChores).first { $0.id == id }?.title ?? "A wheel chore"
        }
    }

    // MARK: Money

    var youOweTotal: Decimal { snapshot.bills.reduce(0) { $0 + Money.youOwe($1, me: meID) } }
    var owedToYouTotal: Decimal { snapshot.bills.reduce(0) { $0 + Money.owedToYou($1, me: meID) } }

    // MARK: Calendar

    func events(on day: Date) -> [Event] {
        snapshot.events
            .filter { Recurrence.occurs(start: $0.start, repeat: $0.repeat, until: $0.repeatUntil, on: day) }
            .sorted { $0.start < $1.start }
    }

    func reservations(on day: Date) -> [Reservation] {
        snapshot.reservations
            .filter { Recurrence.occurs(start: $0.start, repeat: $0.repeat, until: $0.repeatUntil, on: day) }
            .sorted { Recurrence.interval(start: $0.start, end: $0.end, on: day).start < Recurrence.interval(start: $1.start, end: $1.end, on: day).start }
    }

    func chores(on day: Date) -> [Chore] {
        visibleChores.filter { Calendar.current.isDate($0.dueAt, inSameDayAs: day) }
    }
}

extension HouseholdStore {
    /// A store with the sample household, for previews.
    static var preview: HouseholdStore {
        let sample = SampleData.casaGirasol()
        return HouseholdStore(snapshot: sample.snapshot, meID: sample.meID)
    }
}
