import Foundation

/// The sample household from the web prototype, Casa Girasol, with dates relative to today
/// so the app always looks lived-in.
enum SampleData {
    static let inviteCode = "GIR-4821"

    static let meProfile = Profile(id: UUID(), name: "You", initials: "Y")

    static func casaGirasol(me profile: Profile = meProfile, now: Date = .now) -> (snapshot: HouseholdSnapshot, meID: UUID) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        func at(_ dayOffset: Int, _ hour: Double) -> Date {
            let day = cal.date(byAdding: .day, value: dayOffset, to: today)!
            return day.addingTimeInterval(hour * 3600)
        }
        let joined = cal.date(byAdding: .month, value: -3, to: today)!

        func roommate(_ name: String, _ initials: String, _ color: String, home: Bool, order: Int, profileID: UUID = UUID()) -> Roommate {
            Roommate(id: UUID(), profileID: profileID, name: name, initials: initials, colorHex: color, isHome: home,
                     joinedAt: joined.addingTimeInterval(Double(order) * 60))
        }
        let you = roommate(profile.name, profile.initials, "3BB2FF", home: true, order: 0, profileID: profile.id)
        let sofi = roommate("Sofi", "S", "FF8A80", home: true, order: 1)
        let diego = roommate("Diego", "D", "FFC83D", home: false, order: 2)
        let mara = roommate("Mara", "M", "FF8FC0", home: true, order: 3)
        let everyone = [you, sofi, diego, mara]

        // The wheel started on a Monday a few weeks back.
        let weekday = cal.component(.weekday, from: today) // 1 = Sunday
        let thisMonday = cal.date(byAdding: .day, value: -((weekday + 5) % 7), to: today)!
        let wheelStart = cal.date(byAdding: .day, value: -21, to: thisMonday)!

        let household = Household(id: UUID(), name: "Casa Girasol", inviteCode: inviteCode, wheelFrequency: .weekly, wheelStartDate: wheelStart)

        let slices = [
            Slice(id: UUID(), name: "Bathroom", position: 0, wheelChores: [
                WheelChore(id: UUID(), title: "Clean the bathroom", symbol: "bathtub.fill"),
                WheelChore(id: UUID(), title: "Take out the trash", symbol: "trash.fill"),
            ]),
            Slice(id: UUID(), name: "Living room", position: 1, wheelChores: [
                WheelChore(id: UUID(), title: "Vacuum the living room", symbol: "sofa.fill"),
                WheelChore(id: UUID(), title: "Water the plants", symbol: "leaf.fill"),
            ]),
            Slice(id: UUID(), name: "Kitchen", position: 2, wheelChores: [
                WheelChore(id: UUID(), title: "Sweep and mop", symbol: "bubbles.and.sparkles.fill"),
                WheelChore(id: UUID(), title: "Wipe the kitchen counters", symbol: "hands.and.sparkles"),
            ]),
            Slice(id: UUID(), name: "Deep clean", position: 3, wheelChores: [
                WheelChore(id: UUID(), title: "Clean the oven", symbol: "oven"),
                WheelChore(id: UUID(), title: "Clean the fridge", symbol: "refrigerator.fill"),
            ]),
        ]
        let turn = ChoreWheel.turnIndex(frequency: .weekly, start: wheelStart, now: now)

        func chore(_ title: String, _ symbol: String, _ room: Room, owner: Roommate, day: Int, hour: Double?, done: Bool = false, isPrivate: Bool = false) -> Chore {
            Chore(id: UUID(), title: title, symbol: symbol, room: room, dueAt: at(day, hour ?? 0), hasDueTime: hour != nil,
                  isDone: done, doneAt: done ? now : nil, isPrivate: isPrivate, creatorID: owner.id, ownerID: owner.id)
        }

        let chores = [
            chore("Do my dishes", "fork.knife", .kitchen, owner: you, day: 0, hour: 20),
            chore("Take out the recycling", "arrow.3.trianglepath", .kitchen, owner: you, day: 1, hour: 8.5),
            chore("Do the laundry", "washer.fill", .other, owner: you, day: 1, hour: 13),
            chore("Make my bed", "bed.double.fill", .other, owner: you, day: 0, hour: nil, done: true, isPrivate: true),
            chore("Wash my dishes", "fork.knife", .kitchen, owner: diego, day: -1, hour: nil),
            chore("Clean my room", "bubbles.and.sparkles.fill", .other, owner: mara, day: 2, hour: 10, isPrivate: true),
            chore("Rake the leaves on the terrace", "tree.fill", .other, owner: sofi, day: 0, hour: nil, done: true),
            chore("Water the plants", "leaf.fill", .livingRoom, owner: sofi, day: 1, hour: 9.5),
            chore("Wipe the kitchen counters", "hands.and.sparkles", .kitchen, owner: diego, day: 1, hour: 15.5),
        ]

        // Every past turn got done, except that last turn Diego missed one chore in his slice.
        // That gives you a streak and the household one missed wheel chore. Sofi has started this turn.
        var checkOffs: [WheelCheckOff] = []
        for pastTurn in 0..<turn {
            for slice in slices {
                guard let owner = ChoreWheel.owner(of: slice, turn: pastTurn, roommates: everyone) else { continue }
                for (index, chore) in slice.wheelChores.enumerated() {
                    let missed = pastTurn == turn - 1 && owner.id == diego.id && index == 0
                    if missed { continue }
                    checkOffs.append(WheelCheckOff(id: UUID(), wheelChoreID: chore.id, turnIndex: pastTurn, roommateID: owner.id,
                                                   checkedAt: at(-7 * (turn - pastTurn) + 5, 12)))
                }
            }
        }
        if let sofisSlice = slices.first(where: { ChoreWheel.owner(of: $0, turn: turn, roommates: everyone)?.id == sofi.id }),
           let first = sofisSlice.wheelChores.first {
            checkOffs.append(WheelCheckOff(id: UUID(), wheelChoreID: first.id, turnIndex: turn, roommateID: sofi.id, checkedAt: at(0, 9)))
        }

        let wheelChanges = [
            WheelChange(id: UUID(), kind: .addWheelChore(sliceID: slices[1].id, title: "Clean the windows", symbol: "window.vertical.closed"),
                        proposerID: sofi.id, createdAt: at(-1, 18), votes: [sofi.id: true, diego.id: true, mara.id: true]),
        ]

        let all = everyone.map(\.id)
        let bills = [
            Bill(id: UUID(), title: "Wi‑Fi", kind: .wifi, amount: 74, dueDate: at(3, 0), payerID: diego.id,
                 shares: settled(Money.evenShares(amount: 74, between: all, payerID: diego.id, now: now), [mara.id])),
            Bill(id: UUID(), title: "Electricity", kind: .power, amount: 125, dueDate: at(-5, 0), payerID: sofi.id,
                 shares: Money.evenShares(amount: 125, between: all, payerID: sofi.id, now: now)),
            Bill(id: UUID(), title: "Water", kind: .water, amount: 48, dueDate: at(1, 0), payerID: you.id,
                 shares: settled(Money.evenShares(amount: 48, between: all, payerID: you.id, now: now), [mara.id])),
        ]

        let supplies = [
            Supply(id: UUID(), name: "Oat milk", buyerID: diego.id, createdAt: at(-2, 9)),
            Supply(id: UUID(), name: "Eggs", buyerID: you.id, createdAt: at(-2, 9)),
            Supply(id: UUID(), name: "Spinach", buyerID: mara.id, createdAt: at(-1, 9)),
            Supply(id: UUID(), name: "Dish soap", buyerID: sofi.id, createdAt: at(-1, 9)),
            Supply(id: UUID(), name: "Bananas", buyerID: nil, createdAt: at(0, 8)),
            Supply(id: UUID(), name: "Toilet paper", buyerID: sofi.id, isBought: true, boughtAt: at(-1, 17), createdAt: at(-3, 9)),
        ]

        let events = [
            Event(id: UUID(), title: "Cook dinner together", start: at(0, 18.5), end: at(0, 19.5), color: .brand, creatorID: you.id,
                  invites: [Invite(roommateID: sofi.id, rsvp: .yes), Invite(roommateID: mara.id)],
                  timeChange: TimeChange(requesterID: sofi.id, proposedStart: at(0, 19), proposedEnd: at(0, 20), message: "Class runs late tonight")),
            Event(id: UUID(), title: "Movie night", start: at(0, 21), end: at(0, 23), color: .rose, creatorID: diego.id,
                  invites: [Invite(roommateID: you.id), Invite(roommateID: mara.id, rsvp: .yes), Invite(roommateID: sofi.id)]),
            Event(id: UUID(), title: "Landlord visit · fix the sink", start: at(2, 11), end: at(2, 12), color: .butter, creatorID: you.id, invites: []),
            Event(id: UUID(), title: "Study session", start: at(1, 17), end: at(1, 18), color: .sky, creatorID: sofi.id,
                  invites: [Invite(roommateID: mara.id, rsvp: .yes)]),
            Event(id: UUID(), title: "House meeting · bills and chores", start: at(3, 17), end: at(3, 18), color: .butter, creatorID: you.id,
                  invites: [Invite(roommateID: sofi.id, rsvp: .yes), Invite(roommateID: diego.id, rsvp: .yes), Invite(roommateID: mara.id)]),
        ]

        let reservations = [
            Reservation(id: UUID(), room: .bathroom, start: at(-7, 7), end: at(-7, 7.5), repeat: .daily, roommateID: sofi.id),
            Reservation(id: UUID(), room: .bathroom, start: at(-7, 7.5), end: at(-7, 8), repeat: .daily, roommateID: diego.id),
            Reservation(id: UUID(), room: .bathroom, start: at(-7, 8), end: at(-7, 8.5), repeat: .daily, roommateID: you.id),
            Reservation(id: UUID(), room: .bathroom, start: at(-7, 21.5), end: at(-7, 22), repeat: .daily, roommateID: mara.id),
            Reservation(id: UUID(), room: .kitchen, start: at(1, 10), end: at(1, 12), roommateID: sofi.id),
            Reservation(id: UUID(), room: .livingRoom, start: at(1, 18), end: at(1, 20), roommateID: you.id,
                        takeover: Takeover(requesterID: mara.id, message: "Could I have the living room? Friends are coming over.")),
        ]

        let snapshot = HouseholdSnapshot(household: household, roommates: everyone, chores: chores, slices: slices,
                                         checkOffs: checkOffs, wheelChanges: wheelChanges, bills: bills,
                                         supplies: supplies, events: events, reservations: reservations)
        return (snapshot, you.id)
    }

    /// A brand-new household with only you in it and a starter wheel.
    static func newHousehold(named name: String, me profile: Profile, now: Date = .now) -> (snapshot: HouseholdSnapshot, meID: UUID) {
        let today = Calendar.current.startOfDay(for: now)
        let you = Roommate(id: UUID(), profileID: profile.id, name: profile.name, initials: profile.initials, colorHex: "3BB2FF", isHome: true, joinedAt: now)
        let code = "\(String(name.uppercased().filter(\.isLetter).prefix(3)).padding(toLength: 3, withPad: "X", startingAt: 0))-\(Int.random(in: 1000...9999))"
        let household = Household(id: UUID(), name: name, inviteCode: code, wheelFrequency: .weekly, wheelStartDate: today)
        let slices = [
            Slice(id: UUID(), name: "Kitchen", position: 0, wheelChores: [WheelChore(id: UUID(), title: "Wipe the counters", symbol: "hands.and.sparkles")]),
            Slice(id: UUID(), name: "Bathroom", position: 1, wheelChores: [WheelChore(id: UUID(), title: "Clean the bathroom", symbol: "bathtub.fill")]),
        ]
        return (HouseholdSnapshot(household: household, roommates: [you], slices: slices), you.id)
    }

    private static func settled(_ shares: [Share], _ ids: [UUID]) -> [Share] {
        shares.map { share in
            var share = share
            if ids.contains(share.roommateID) { share.isSettled = true; share.settledAt = .now }
            return share
        }
    }
}
