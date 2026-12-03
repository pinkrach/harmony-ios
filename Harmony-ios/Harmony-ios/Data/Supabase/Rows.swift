import Foundation

/// One Codable type per database table. Property names match the column names (snake_case) on purpose,
/// so they line up with supabase/migrations without a CodingKeys list on every type.
/// Only the Supabase repository uses these; the rest of the app uses the models in Model/Domain.swift.
nonisolated enum DB {
    nonisolated struct Household: Codable {
        var id: UUID
        var name: String
        var invite_code: String
        var wheel_frequency: String
        var wheel_start_date: String
    }

    nonisolated struct Profile: Codable {
        var name: String
        var initials: String
        // Only loaded for your own profile; roommates' profiles come back with name and initials only.
        var notify_chores: Bool?
        var notify_calendar: Bool?
        var notify_money: Bool?
    }

    nonisolated struct Roommate: Codable {
        var id: UUID
        var household_id: UUID
        var profile_id: UUID
        var color_hex: String
        var is_home: Bool
        var joined_at: Date
        var left_at: Date?
        var profiles: Profile?
    }

    nonisolated struct Chore: Codable {
        var id: UUID
        var household_id: UUID
        var title: String
        var symbol: String
        var room: String
        var due_at: Date
        var has_due_time: Bool
        var is_done: Bool
        var done_at: Date?
        var is_private: Bool
        var creator_id: UUID
        var owner_id: UUID?
    }

    nonisolated struct Slice: Codable {
        var id: UUID
        var name: String
        var position: Int
    }

    nonisolated struct WheelChore: Codable {
        var id: UUID
        var slice_id: UUID
        var title: String
        var symbol: String
    }

    nonisolated struct CheckOff: Codable {
        var id: UUID?
        var household_id: UUID
        var wheel_chore_id: UUID
        var turn_index: Int
        var roommate_id: UUID
        var checked_at: Date?
    }

    nonisolated struct WheelChange: Codable {
        var id: UUID
        var kind: String
        var status: String
        var slice_id: UUID?
        var wheel_chore_id: UUID?
        var new_title: String?
        var new_symbol: String?
        var new_frequency: String?
        var proposer_id: UUID
        var created_at: Date
    }

    nonisolated struct Vote: Codable {
        var wheel_change_id: UUID
        var roommate_id: UUID
        var approve: Bool
    }

    nonisolated struct Complaint: Codable {
        var id: UUID
        var chore_id: UUID?
        var wheel_chore_id: UUID?
        var text: String
        var created_at: Date
        var is_resolved: Bool
        var plus_ones: Int
    }

    nonisolated struct ComplaintAuthor: Codable {
        var complaint_id: UUID
    }

    nonisolated struct Bill: Codable {
        var id: UUID
        var household_id: UUID
        var title: String
        var kind: String
        var amount: Decimal
        var due_date: String
        var payer_id: UUID
    }

    nonisolated struct Share: Codable {
        var id: UUID
        var household_id: UUID
        var bill_id: UUID
        var roommate_id: UUID
        var amount: Decimal
        var is_settled: Bool
        var settled_at: Date?
    }

    nonisolated struct Supply: Codable {
        var id: UUID?
        var household_id: UUID
        var name: String
        var buyer_id: UUID?
        var is_bought: Bool
        var bought_at: Date?
        var created_at: Date?
    }

    nonisolated struct Event: Codable {
        var id: UUID
        var household_id: UUID
        var title: String
        var start_at: Date
        var end_at: Date
        var color: String
        var `repeat`: String
        var repeat_until: String?
        var creator_id: UUID?
    }

    nonisolated struct Invite: Codable {
        var household_id: UUID
        var event_id: UUID
        var roommate_id: UUID
        var rsvp: String
    }

    nonisolated struct TimeChange: Codable {
        var household_id: UUID
        var event_id: UUID
        var requester_id: UUID
        var proposed_start: Date
        var proposed_end: Date
        var message: String?
        var status: String
    }

    nonisolated struct Reservation: Codable {
        var id: UUID
        var household_id: UUID
        var room: String
        var start_at: Date
        var end_at: Date
        var `repeat`: String
        var repeat_until: String?
        var roommate_id: UUID
        var event_id: UUID?
    }

    nonisolated struct Takeover: Codable {
        var household_id: UUID
        var reservation_id: UUID
        var requester_id: UUID
        var message: String?
        var status: String
    }

    /// The roommate row for whoever is signed in.
    nonisolated struct Membership: Codable {
        var id: UUID
        var household_id: UUID
        var left_at: Date?
    }
}

// MARK: - Rows → app models

extension DB.Roommate {
    var model: Roommate {
        Roommate(id: id, profileID: profile_id, name: profiles?.name ?? "Roommate", initials: profiles?.initials ?? "?",
                 colorHex: color_hex, isHome: is_home, joinedAt: joined_at, leftAt: left_at)
    }
}

extension DB.Chore {
    var model: Chore {
        Chore(id: id, title: title, symbol: symbol, room: Room(rawValue: room) ?? .other, dueAt: due_at, hasDueTime: has_due_time,
              isDone: is_done, doneAt: done_at, isPrivate: is_private, creatorID: creator_id, ownerID: owner_id)
    }

    init(_ chore: Chore, household: UUID) {
        self.init(id: chore.id, household_id: household, title: chore.title, symbol: chore.symbol, room: chore.room.rawValue,
                  due_at: chore.dueAt, has_due_time: chore.hasDueTime, is_done: chore.isDone, done_at: chore.doneAt,
                  is_private: chore.isPrivate, creator_id: chore.creatorID, owner_id: chore.ownerID)
    }
}

extension DB.WheelChange {
    func model(votes: [DB.Vote]) -> WheelChange? {
        let kind: WheelChange.Kind
        switch self.kind {
        case "add":
            guard let slice_id, let new_title else { return nil }
            kind = .addWheelChore(sliceID: slice_id, title: new_title, symbol: new_symbol ?? "sparkles")
        case "remove":
            guard let wheel_chore_id else { return nil }
            kind = .removeWheelChore(wheelChoreID: wheel_chore_id)
        default:
            guard let frequency = new_frequency.flatMap(WheelFrequency.init(rawValue:)) else { return nil }
            kind = .changeFrequency(frequency)
        }
        let status: WheelChange.Status = switch self.status {
        case "applied": .applied
        case "rejected": .rejected
        case "expired": .expired
        default: .open
        }
        let ballots = votes.filter { $0.wheel_change_id == id }
        return WheelChange(id: id, kind: kind, status: status, proposerID: proposer_id, createdAt: created_at,
                           votes: Dictionary(uniqueKeysWithValues: ballots.map { ($0.roommate_id, $0.approve) }))
    }
}

extension RSVP {
    init(_ text: String) {
        self = switch text {
        case "yes": .yes
        case "no": .no
        default: .pending
        }
    }

    var text: String {
        switch self {
        case .pending: "pending"
        case .yes: "yes"
        case .no: "no"
        }
    }
}
