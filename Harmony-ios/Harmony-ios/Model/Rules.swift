import Foundation

// The household's rules as plain functions with no UI and no storage.
// They're what the unit tests cover, and they stay the same when Supabase arrives.

// MARK: - Chore wheel

nonisolated enum ChoreWheel {
    /// How many times the wheel has turned since it started. Never negative.
    static func turnIndex(frequency: WheelFrequency, start: Date, now: Date, calendar: Calendar = .current) -> Int {
        let from = calendar.startOfDay(for: start)
        let to = calendar.startOfDay(for: now)
        guard to >= from else { return 0 }
        switch frequency {
        case .daily:
            return calendar.dateComponents([.day], from: from, to: to).day ?? 0
        case .weekly:
            return (calendar.dateComponents([.day], from: from, to: to).day ?? 0) / 7
        case .monthly:
            return calendar.dateComponents([.month], from: from, to: to).month ?? 0
        case .quarterly:
            return (calendar.dateComponents([.month], from: from, to: to).month ?? 0) / 3
        }
    }

    /// The days a turn covers.
    static func turnInterval(index: Int, frequency: WheelFrequency, start: Date, calendar: Calendar = .current) -> DateInterval {
        let base = calendar.startOfDay(for: start)
        let (component, size): (Calendar.Component, Int) = switch frequency {
        case .daily: (.day, 1)
        case .weekly: (.day, 7)
        case .monthly: (.month, 1)
        case .quarterly: (.month, 3)
        }
        let begin = calendar.date(byAdding: component, value: index * size, to: base) ?? base
        let end = calendar.date(byAdding: component, value: size, to: begin) ?? begin
        return DateInterval(start: begin, end: end)
    }

    /// Which roommate, by position, owns a slice on a given turn.
    static func ownerIndex(slicePosition: Int, turn: Int, roommateCount: Int) -> Int? {
        guard roommateCount > 0 else { return nil }
        return ((slicePosition + turn) % roommateCount + roommateCount) % roommateCount
    }

    /// Current roommates in the order the wheel uses: whoever joined first is position 0.
    static func wheelOrder(_ roommates: [Roommate]) -> [Roommate] {
        roommates.filter { !$0.isFormer }.sorted { $0.joinedAt < $1.joinedAt }
    }

    static func owner(of slice: Slice, turn: Int, roommates: [Roommate]) -> Roommate? {
        let order = wheelOrder(roommates)
        guard let index = ownerIndex(slicePosition: slice.position, turn: turn, roommateCount: order.count) else { return nil }
        return order[index]
    }

    /// Records one vote and works out what happens to the wheel change.
    /// Everyone current saying yes applies it, a single no rejects it, and after 7 days it expires.
    static func cast(_ approve: Bool, by voter: UUID, on change: WheelChange, currentRoommateIDs: Set<UUID>, now: Date) -> WheelChange {
        var change = change
        guard change.status == .open else { return change }
        if now > change.expiresAt {
            change.status = .expired
            return change
        }
        change.votes[voter] = approve
        if !approve {
            change.status = .rejected
        } else if currentRoommateIDs.allSatisfy({ change.votes[$0] == true }) {
            change.status = .applied
        }
        return change
    }
}

// MARK: - Home health

nonisolated enum Zone: CaseIterable {
    case needsLove, gettingThere, thriving

    var title: String {
        switch self {
        case .needsLove: "Needs love"
        case .gettingThere: "Getting there"
        case .thriving: "Thriving"
        }
    }

    var headline: String {
        switch self {
        case .needsLove: "Your home needs some love"
        case .gettingThere: "Your home is getting there"
        case .thriving: "Your home is thriving"
        }
    }
}

/// How well the household is keeping up right now.
nonisolated struct HomeHealth: Equatable {
    var lateChores: Int
    var missedWheelChores: Int
    var overdueShares: Int

    /// 0–100. Each problem takes points off.
    var score: Int {
        max(0, 100 - lateChores * 12 - missedWheelChores * 8 - overdueShares * 10)
    }

    var zone: Zone {
        switch score {
        case 67...: .thriving
        case 34...: .gettingThere
        default: .needsLove
        }
    }
}

// MARK: - Money

nonisolated enum Money {
    /// Splits an amount evenly to the cent. Leftover cents go to the first roommates in the list.
    /// The payer's own share starts settled.
    static func evenShares(amount: Decimal, between roommateIDs: [UUID], payerID: UUID, now: Date) -> [Share] {
        guard !roommateIDs.isEmpty else { return [] }
        var cents = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &cents, 0, .plain)
        let total = NSDecimalNumber(decimal: rounded).intValue
        let base = total / roommateIDs.count
        let leftover = total % roommateIDs.count
        return roommateIDs.enumerated().map { index, id in
            let shareCents = base + (index < leftover ? 1 : 0)
            let isPayer = id == payerID
            return Share(id: UUID(), roommateID: id, amount: Decimal(shareCents) / 100, isSettled: isPayer, settledAt: isPayer ? now : nil)
        }
    }

    /// What I still owe the payer for this bill.
    static func youOwe(_ bill: Bill, me: UUID) -> Decimal {
        guard bill.payerID != me else { return 0 }
        return bill.shares.filter { $0.roommateID == me && !$0.isSettled }.reduce(0) { $0 + $1.amount }
    }

    /// What the others still owe me for a bill I paid.
    static func owedToYou(_ bill: Bill, me: UUID) -> Decimal {
        guard bill.payerID == me else { return 0 }
        return bill.shares.filter { $0.roommateID != me && !$0.isSettled }.reduce(0) { $0 + $1.amount }
    }

    static func isOverdue(_ share: Share, of bill: Bill, now: Date, calendar: Calendar = .current) -> Bool {
        !share.isSettled && calendar.startOfDay(for: bill.dueDate) < calendar.startOfDay(for: now)
    }
}

// MARK: - Calendar

nonisolated enum Recurrence {
    /// Does something that starts on `start` and repeats happen on `day`?
    static func occurs(start: Date, repeat rule: Repeat, until: Date?, on day: Date, calendar: Calendar = .current) -> Bool {
        let first = calendar.startOfDay(for: start)
        let target = calendar.startOfDay(for: day)
        if first == target { return true }
        guard rule != .none, target > first else { return false }
        if let until, target > calendar.startOfDay(for: until) { return false }
        let weekday = calendar.component(.weekday, from: target) // 1 = Sunday
        switch rule {
        case .none: return false
        case .daily: return true
        case .weekdays: return (2...6).contains(weekday)
        case .weekends: return weekday == 1 || weekday == 7
        case .weekly: return weekday == calendar.component(.weekday, from: first)
        }
    }

    /// The same start and end times moved onto `day`.
    static func interval(start: Date, end: Date, on day: Date, calendar: Calendar = .current) -> DateInterval {
        let shift = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: day)).day ?? 0
        let s = calendar.date(byAdding: .day, value: shift, to: start) ?? start
        let e = calendar.date(byAdding: .day, value: shift, to: end) ?? end
        return DateInterval(start: s, end: max(s, e))
    }

    /// The existing reservation that would clash with `candidate`, if any.
    /// Only the same room counts, and touching end-to-start is fine.
    static func conflict(for candidate: Reservation, in existing: [Reservation], calendar: Calendar = .current) -> Reservation? {
        let others = existing.filter { $0.id != candidate.id && $0.room == candidate.room }
        guard !others.isEmpty else { return nil }
        let repeats = candidate.repeat != .none || others.contains { $0.repeat != .none }
        let days = repeats ? 60 : 1
        let firstDay = calendar.startOfDay(for: candidate.start)
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay) else { continue }
            guard occurs(start: candidate.start, repeat: candidate.repeat, until: candidate.repeatUntil, on: day, calendar: calendar) else { continue }
            let mine = interval(start: candidate.start, end: candidate.end, on: day, calendar: calendar)
            for other in others where occurs(start: other.start, repeat: other.repeat, until: other.repeatUntil, on: day, calendar: calendar) {
                let theirs = interval(start: other.start, end: other.end, on: day, calendar: calendar)
                if mine.start < theirs.end && theirs.start < mine.end { return other }
            }
        }
        return nil
    }
}
