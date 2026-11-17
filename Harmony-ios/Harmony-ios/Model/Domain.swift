import Foundation

// The words here match CONTEXT.md. If a name changes there, change it here too.

// MARK: - People and places

/// A person's own details, which move with them from one household to the next.
nonisolated struct Profile: Identifiable, Hashable {
    let id: UUID
    var name: String
    var initials: String
    var notifyChores = true
    var notifyCalendar = true
    var notifyMoney = true
}

/// One shared apartment and everything its roommates track together.
nonisolated struct Household: Identifiable, Hashable {
    let id: UUID
    var name: String
    /// Permanent. A person enters it to join.
    var inviteCode: String
    var wheelFrequency: WheelFrequency
    /// The day turn 0 of the chore wheel began.
    var wheelStartDate: Date

    static let maxRoommates = 6
}

/// A person's place in one household.
nonisolated struct Roommate: Identifiable, Hashable {
    let id: UUID
    var profileID: UUID
    var name: String
    var initials: String
    var colorHex: String
    var isHome: Bool
    var joinedAt: Date
    /// Set once they leave. A former roommate still appears on past records.
    var leftAt: Date?

    var isFormer: Bool { leftAt != nil }
}

/// A shared space that chores belong to and that can be reserved.
nonisolated enum Room: String, CaseIterable, Identifiable, Hashable {
    case kitchen, livingRoom, bathroom, other

    var id: Self { self }

    var title: String {
        switch self {
        case .kitchen: "Kitchen"
        case .livingRoom: "Living room"
        case .bathroom: "Bathroom"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .kitchen: "frying.pan"
        case .livingRoom: "sofa"
        case .bathroom: "shower"
        case .other: "house"
        }
    }

    /// The icon a new chore in this room starts with.
    var choreSymbol: String {
        switch self {
        case .kitchen: "fork.knife"
        case .livingRoom: "sofa.fill"
        case .bathroom: "bathtub.fill"
        case .other: "sparkles"
        }
    }
}

// MARK: - Chores

/// A one-off job with a due date and one owner.
nonisolated struct Chore: Identifiable, Hashable {
    let id: UUID
    var title: String
    var symbol: String
    var room: Room
    var dueAt: Date
    /// False means "any time that day".
    var hasDueTime: Bool
    var isDone = false
    var doneAt: Date?
    var isPrivate = false
    var creatorID: UUID
    /// Empty after the owner leaves the household.
    var ownerID: UUID?

    /// A shared chore past its due date and not done.
    func isLate(now: Date, calendar: Calendar = .current) -> Bool {
        guard !isDone, !isPrivate else { return false }
        if hasDueTime { return dueAt < now }
        return calendar.startOfDay(for: dueAt) < calendar.startOfDay(for: now)
    }
}

/// How often the chore wheel turns.
nonisolated enum WheelFrequency: String, CaseIterable, Identifiable, Hashable {
    case daily, weekly, monthly, quarterly

    var id: Self { self }

    var title: String {
        switch self {
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .quarterly: "Every 3 months"
        }
    }

    /// What the current turn is called.
    var currentTurnLabel: String {
        switch self {
        case .daily: "Today"
        case .weekly: "This week"
        case .monthly: "This month"
        case .quarterly: "These 3 months"
        }
    }
}

/// A group of wheel chores one roommate owns for a turn. Its owner is computed, never stored.
nonisolated struct Slice: Identifiable, Hashable {
    let id: UUID
    var name: String
    var position: Int
    var wheelChores: [WheelChore]
}

/// A recurring job in a slice. Whoever owns the slice checks it off once per turn.
nonisolated struct WheelChore: Identifiable, Hashable {
    let id: UUID
    var title: String
    var symbol: String
}

/// A wheel chore checked off for one turn.
nonisolated struct WheelCheckOff: Identifiable, Hashable {
    let id: UUID
    var wheelChoreID: UUID
    var turnIndex: Int
    var roommateID: UUID
    var checkedAt: Date
}

/// A suggested edit to the chore wheel. It applies only when every current roommate votes yes.
nonisolated struct WheelChange: Identifiable, Hashable {
    nonisolated enum Kind: Hashable {
        case addWheelChore(sliceID: UUID, title: String, symbol: String)
        case removeWheelChore(wheelChoreID: UUID)
        case changeFrequency(WheelFrequency)
    }

    nonisolated enum Status: Hashable { case open, applied, rejected, expired }

    let id: UUID
    var kind: Kind
    var status: Status = .open
    var proposerID: UUID
    var createdAt: Date
    /// One entry per roommate who has voted. The proposer starts as yes.
    var votes: [UUID: Bool]

    var expiresAt: Date { createdAt.addingTimeInterval(7 * 24 * 3600) }
}

/// An anonymous note that a shared chore or wheel chore was missed.
nonisolated struct Complaint: Identifiable, Hashable {
    nonisolated enum Target: Hashable {
        case chore(UUID)
        case wheelChore(UUID)
    }

    let id: UUID
    var target: Target
    var text: String
    var createdAt: Date
    var isResolved = false
    var plusOnes = 0
    /// The only thing the app knows about the author: whether it's you. The database hides the rest.
    var isMine = false
}

// MARK: - Money

nonisolated enum BillKind: String, CaseIterable, Identifiable, Hashable {
    case wifi, power, water, rent, gas, other

    var id: Self { self }

    var title: String {
        switch self {
        case .wifi: "Wi‑Fi"
        case .power: "Electricity"
        case .water: "Water"
        case .rent: "Rent"
        case .gas: "Gas"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .wifi: "wifi"
        case .power: "bolt.fill"
        case .water: "drop.fill"
        case .rent: "house.fill"
        case .gas: "flame.fill"
        case .other: "doc.text.fill"
        }
    }
}

/// An expense one roommate paid up front, split between roommates.
nonisolated struct Bill: Identifiable, Hashable {
    let id: UUID
    var title: String
    var kind: BillKind
    var amount: Decimal
    var dueDate: Date
    var payerID: UUID
    var shares: [Share]
}

/// One roommate's part of a bill. The payer has one too, which starts settled.
nonisolated struct Share: Identifiable, Hashable {
    let id: UUID
    var roommateID: UUID
    var amount: Decimal
    var isSettled = false
    var settledAt: Date?
}

// MARK: - Supplies

/// Something the household shares and needs to restock, food included.
nonisolated struct Supply: Identifiable, Hashable {
    let id: UUID
    var name: String
    var buyerID: UUID?
    var isBought = false
    var boughtAt: Date?
    var createdAt: Date
}

// MARK: - Calendar

nonisolated enum Repeat: String, CaseIterable, Identifiable, Hashable {
    case none, daily, weekdays, weekends, weekly

    var id: Self { self }

    var title: String {
        switch self {
        case .none: "Doesn’t repeat"
        case .daily: "Every day"
        case .weekdays: "Weekdays"
        case .weekends: "Weekends"
        case .weekly: "Every week"
        }
    }
}

nonisolated enum RSVP: Hashable { case pending, yes, no }

nonisolated enum RequestStatus: Hashable { case open, accepted, declined }

nonisolated enum EventColor: String, CaseIterable, Identifiable, Hashable {
    case brand, butter, sky, rose, leaf

    var id: Self { self }
}

/// A plan on the shared calendar. Events may overlap each other.
nonisolated struct Event: Identifiable, Hashable {
    let id: UUID
    var title: String
    var start: Date
    var end: Date
    var color: EventColor
    var `repeat`: Repeat = .none
    var repeatUntil: Date?
    /// Empty after the creator leaves.
    var creatorID: UUID?
    var invites: [Invite]
    var timeChange: TimeChange?
}

/// A roommate asked to an event, and their answer.
nonisolated struct Invite: Hashable {
    var roommateID: UUID
    var rsvp: RSVP = .pending
}

/// A request to an event's creator to move it.
nonisolated struct TimeChange: Hashable {
    var requesterID: UUID
    var proposedStart: Date
    var proposedEnd: Date
    var message: String?
    var status: RequestStatus = .open
}

/// One roommate's claim on a room for a span of time. Two for the same room never overlap.
nonisolated struct Reservation: Identifiable, Hashable {
    let id: UUID
    var room: Room
    var start: Date
    var end: Date
    var `repeat`: Repeat = .none
    var repeatUntil: Date?
    var roommateID: UUID
    var eventID: UUID?
    var takeover: Takeover?
}

/// A request to a roommate to hand over their reservation.
nonisolated struct Takeover: Hashable {
    var requesterID: UUID
    var message: String?
    var status: RequestStatus = .open
}
