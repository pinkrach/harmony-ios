import Foundation
import Supabase

/// Reads and writes one household in Supabase. It's the second implementation of `HouseholdRepository`;
/// the screens don't know which one they're using.
///
/// Privacy and household rules are enforced by the database (row-level security and functions in
/// supabase/migrations), so a change the rules refuse comes back as an error here.
final class SupabaseHouseholdRepository: HouseholdRepository {
    private let client: SupabaseClient
    let householdID: UUID

    init(client: SupabaseClient, householdID: UUID) {
        self.client = client
        self.householdID = householdID
    }

    /// Several actions get their final shape from the database (votes, +1s, new ids), so reload after each change.
    var reloadsAfterChanges: Bool { true }

    // MARK: Load

    func loadHousehold() async throws -> HouseholdSnapshot {
        let hid = householdID
        async let household: DB.Household = client.from("households").select().eq("id", value: hid).single().execute().value
        async let roommates: [DB.Roommate] = client.from("roommates").select("*, profiles(name, initials)").eq("household_id", value: hid).execute().value
        async let chores: [DB.Chore] = client.from("chores").select().eq("household_id", value: hid).execute().value
        async let slices: [DB.Slice] = client.from("slices").select("id, name, position").eq("household_id", value: hid).order("position").execute().value
        async let wheelChores: [DB.WheelChore] = client.from("wheel_chores").select("id, slice_id, title, symbol").eq("household_id", value: hid).execute().value
        async let checkOffs: [DB.CheckOff] = client.from("wheel_check_offs").select().eq("household_id", value: hid).execute().value
        async let changes: [DB.WheelChange] = client.from("wheel_changes").select().eq("household_id", value: hid).eq("status", value: "open").execute().value
        async let votes: [DB.Vote] = client.from("votes").select("wheel_change_id, roommate_id, approve").eq("household_id", value: hid).execute().value
        async let complaints: [DB.Complaint] = client.from("complaints").select().eq("household_id", value: hid).eq("is_resolved", value: false).execute().value
        async let myComplaints: [DB.ComplaintAuthor] = client.from("complaint_authors").select("complaint_id").execute().value
        async let bills: [DB.Bill] = client.from("bills").select().eq("household_id", value: hid).execute().value
        async let shares: [DB.Share] = client.from("shares").select().eq("household_id", value: hid).execute().value
        async let supplies: [DB.Supply] = client.from("supplies").select().eq("household_id", value: hid).execute().value
        async let events: [DB.Event] = client.from("events").select().eq("household_id", value: hid).execute().value
        async let invites: [DB.Invite] = client.from("invites").select().eq("household_id", value: hid).execute().value
        async let timeChanges: [DB.TimeChange] = client.from("time_changes").select().eq("household_id", value: hid).eq("status", value: "open").execute().value
        async let reservations: [DB.Reservation] = client.from("reservations").select().eq("household_id", value: hid).execute().value
        async let takeovers: [DB.Takeover] = client.from("takeovers").select().eq("household_id", value: hid).eq("status", value: "open").execute().value

        let h = try await household
        let allWheelChores = try await wheelChores
        let allVotes = try await votes
        let mine = Set(try await myComplaints.map(\.complaint_id))
        let allShares = try await shares
        let allInvites = try await invites
        let openTimeChanges = try await timeChanges
        let openTakeovers = try await takeovers

        // Each table is mapped on its own, with explicit types, so the compiler doesn't have to solve one huge expression.
        let householdModel = Household(id: h.id, name: h.name, inviteCode: h.invite_code,
                                       wheelFrequency: WheelFrequency(rawValue: h.wheel_frequency) ?? .weekly,
                                       wheelStartDate: DayString.date(h.wheel_start_date))
        let roommateModels: [Roommate] = try await roommates.map(\.model)
        let choreModels: [Chore] = try await chores.map(\.model)

        var sliceModels: [Slice] = []
        for slice in try await slices {
            let chores: [WheelChore] = allWheelChores
                .filter { $0.slice_id == slice.id }
                .map { WheelChore(id: $0.id, title: $0.title, symbol: $0.symbol) }
            sliceModels.append(Slice(id: slice.id, name: slice.name, position: slice.position, wheelChores: chores))
        }

        var checkOffModels: [WheelCheckOff] = []
        for row in try await checkOffs {
            guard let id = row.id else { continue }
            checkOffModels.append(WheelCheckOff(id: id, wheelChoreID: row.wheel_chore_id, turnIndex: row.turn_index,
                                                roommateID: row.roommate_id, checkedAt: row.checked_at ?? .now))
        }

        let changeModels: [WheelChange] = try await changes.compactMap { $0.model(votes: allVotes) }

        var complaintModels: [Complaint] = []
        for row in try await complaints {
            let target: Complaint.Target
            if let choreID = row.chore_id {
                target = .chore(choreID)
            } else if let wheelChoreID = row.wheel_chore_id {
                target = .wheelChore(wheelChoreID)
            } else {
                continue
            }
            complaintModels.append(Complaint(id: row.id, target: target, text: row.text, createdAt: row.created_at,
                                             isResolved: row.is_resolved, plusOnes: row.plus_ones, isMine: mine.contains(row.id)))
        }

        var billModels: [Bill] = []
        for row in try await bills {
            let billShares: [Share] = allShares
                .filter { $0.bill_id == row.id }
                .map { Share(id: $0.id, roommateID: $0.roommate_id, amount: $0.amount, isSettled: $0.is_settled, settledAt: $0.settled_at) }
            billModels.append(Bill(id: row.id, title: row.title, kind: BillKind(rawValue: row.kind) ?? .other, amount: row.amount,
                                   dueDate: DayString.date(row.due_date), payerID: row.payer_id, shares: billShares))
        }

        var supplyModels: [Supply] = []
        for row in try await supplies {
            guard let id = row.id else { continue }
            supplyModels.append(Supply(id: id, name: row.name, buyerID: row.buyer_id, isBought: row.is_bought,
                                       boughtAt: row.bought_at, createdAt: row.created_at ?? .now))
        }

        var eventModels: [Event] = []
        for row in try await events {
            let eventInvites: [Invite] = allInvites
                .filter { $0.event_id == row.id }
                .map { Invite(roommateID: $0.roommate_id, rsvp: RSVP($0.rsvp)) }
            var timeChange: TimeChange?
            if let open = openTimeChanges.first(where: { $0.event_id == row.id }) {
                timeChange = TimeChange(requesterID: open.requester_id, proposedStart: open.proposed_start,
                                        proposedEnd: open.proposed_end, message: open.message)
            }
            eventModels.append(Event(id: row.id, title: row.title, start: row.start_at, end: row.end_at,
                                     color: EventColor(rawValue: row.color) ?? .brand, repeat: Repeat(rawValue: row.repeat) ?? .none,
                                     repeatUntil: row.repeat_until.map(DayString.date), creatorID: row.creator_id,
                                     invites: eventInvites, timeChange: timeChange))
        }

        var reservationModels: [Reservation] = []
        for row in try await reservations {
            var takeover: Takeover?
            if let open = openTakeovers.first(where: { $0.reservation_id == row.id }) {
                takeover = Takeover(requesterID: open.requester_id, message: open.message)
            }
            reservationModels.append(Reservation(id: row.id, room: Room(rawValue: row.room) ?? .other, start: row.start_at, end: row.end_at,
                                                 repeat: Repeat(rawValue: row.repeat) ?? .none, repeatUntil: row.repeat_until.map(DayString.date),
                                                 roommateID: row.roommate_id, eventID: row.event_id, takeover: takeover))
        }

        let snapshot = HouseholdSnapshot(household: householdModel, roommates: roommateModels, chores: choreModels,
                                         slices: sliceModels, checkOffs: checkOffModels, wheelChanges: changeModels,
                                         complaints: complaintModels, bills: billModels, supplies: supplyModels,
                                         events: eventModels, reservations: reservationModels)
        return snapshot
    }

    // MARK: Save

    func perform(_ action: HouseholdAction, by me: UUID) async throws {
        let hid = householdID
        switch action {
        case .addChore(let chore):
            try await client.from("chores").insert(DB.Chore(chore, household: hid)).execute()

        case .updateChore(let chore):
            struct Patch: Encodable {
                var title: String; var symbol: String; var room: String
                var due_at: Date; var has_due_time: Bool; var is_private: Bool; var owner_id: UUID?
            }
            try await client.from("chores")
                .update(Patch(title: chore.title, symbol: chore.symbol, room: chore.room.rawValue, due_at: chore.dueAt,
                              has_due_time: chore.hasDueTime, is_private: chore.isPrivate,
                              owner_id: chore.isPrivate ? me : chore.ownerID))
                .eq("id", value: chore.id)
                .execute()

        case .setChoreDone(let id, let done):
            struct Patch: Encodable { var is_done: Bool; var done_at: Date? }
            try await client.from("chores").update(Patch(is_done: done, done_at: done ? .now : nil)).eq("id", value: id).execute()

        case .deleteChore(let id):
            try await client.from("chores").delete().eq("id", value: id).execute()

        case .setWheelChoreChecked(let wheelChoreID, let turn, let checked):
            if checked {
                try await client.from("wheel_check_offs")
                    .insert(DB.CheckOff(household_id: hid, wheel_chore_id: wheelChoreID, turn_index: turn, roommate_id: me))
                    .execute()
            } else {
                try await client.from("wheel_check_offs").delete()
                    .eq("wheel_chore_id", value: wheelChoreID).eq("turn_index", value: turn).execute()
            }

        case .proposeWheelChange(let kind):
            struct Params: Encodable {
                var p_household: UUID
                var p_kind: String
                var p_slice: UUID?
                var p_wheel_chore: UUID?
                var p_title: String?
                var p_symbol: String?
                var p_frequency: String?
            }
            var params = Params(p_household: hid, p_kind: "add")
            switch kind {
            case .addWheelChore(let sliceID, let title, let symbol):
                params.p_slice = sliceID; params.p_title = title; params.p_symbol = symbol
            case .removeWheelChore(let wheelChoreID):
                params.p_kind = "remove"; params.p_wheel_chore = wheelChoreID
            case .changeFrequency(let frequency):
                params.p_kind = "frequency"; params.p_frequency = frequency.rawValue
            }
            try await client.rpc("propose_wheel_change", params: params).execute()

        case .vote(let changeID, let approve):
            struct Params: Encodable { var p_change: UUID; var p_approve: Bool }
            try await client.rpc("cast_vote", params: Params(p_change: changeID, p_approve: approve)).execute()

        case .fileComplaint(let target, let text):
            struct Params: Encodable { var p_household: UUID; var p_chore: UUID?; var p_wheel_chore: UUID?; var p_text: String }
            var params = Params(p_household: hid, p_text: text)
            switch target {
            case .chore(let id): params.p_chore = id
            case .wheelChore(let id): params.p_wheel_chore = id
            }
            // Optional parameters that are nil must still be sent as null, so encode them explicitly.
            struct Explicit: Encodable {
                var params: Params
                func encode(to encoder: Encoder) throws {
                    var c = encoder.container(keyedBy: Key.self)
                    try c.encode(params.p_household, forKey: .p_household)
                    try c.encode(params.p_chore, forKey: .p_chore)
                    try c.encode(params.p_wheel_chore, forKey: .p_wheel_chore)
                    try c.encode(params.p_text, forKey: .p_text)
                }
                enum Key: String, CodingKey { case p_household, p_chore, p_wheel_chore, p_text }
            }
            try await client.rpc("file_complaint", params: Explicit(params: params)).execute()

        case .resolveComplaint(let id):
            try await client.from("complaints").update(["is_resolved": true]).eq("id", value: id).execute()

        case .withdrawComplaint(let id):
            try await client.rpc("withdraw_complaint", params: ["p_complaint": id]).execute()

        case .addBill(let bill):
            let row = DB.Bill(id: bill.id, household_id: hid, title: bill.title, kind: bill.kind.rawValue, amount: bill.amount,
                              due_date: DayString.string(bill.dueDate), payer_id: bill.payerID)
            try await client.from("bills").insert(row).execute()
            let shares = bill.shares.map {
                DB.Share(id: $0.id, household_id: hid, bill_id: bill.id, roommate_id: $0.roommateID, amount: $0.amount,
                         is_settled: $0.isSettled, settled_at: $0.settledAt)
            }
            try await client.from("shares").insert(shares).execute()

        case .updateBill(let id, let title, let kind, let amount, let dueDate):
            struct Patch: Encodable { var title: String; var kind: String; var amount: Decimal; var due_date: String }
            // Re-split the same way the app does, so every roommate sees the same numbers.
            let current: [DB.Share] = try await client.from("shares").select().eq("bill_id", value: id).execute().value
            let bills: [DB.Bill] = try await client.from("bills").select().eq("id", value: id).execute().value
            guard let bill = bills.first else { return }
            if amount != bill.amount {
                let fresh = Money.evenShares(amount: amount, between: current.map(\.roommate_id), payerID: bill.payer_id, now: .now)
                for share in current {
                    if let match = fresh.first(where: { $0.roommateID == share.roommate_id }) {
                        try await client.from("shares").update(["amount": match.amount]).eq("id", value: share.id).execute()
                    }
                }
            }
            try await client.from("bills")
                .update(Patch(title: title, kind: kind.rawValue, amount: amount, due_date: DayString.string(dueDate)))
                .eq("id", value: id).execute()

        case .deleteBill(let id):
            // Shares go with it (on delete cascade).
            try await client.from("bills").delete().eq("id", value: id).execute()

        case .settleShare(_, let shareID):
            struct Patch: Encodable { var is_settled = true; var settled_at = Date.now }
            try await client.from("shares").update(Patch()).eq("id", value: shareID).execute()

        case .addSupply(let name, let buyerID):
            try await client.from("supplies")
                .insert(DB.Supply(household_id: hid, name: name, buyer_id: buyerID, is_bought: false))
                .execute()

        case .markSupplyBought(let id):
            struct Patch: Encodable { var is_bought = true; var bought_at = Date.now; var buyer_id: UUID }
            try await client.from("supplies").update(Patch(buyer_id: me)).eq("id", value: id).execute()

        case .updateSupply(let id, let name, let buyerID):
            // buyer_id must be sent even when nil, so "Not decided" clears it.
            struct Patch: Encodable {
                var name: String
                var buyer_id: UUID?
                func encode(to encoder: Encoder) throws {
                    var c = encoder.container(keyedBy: Key.self)
                    try c.encode(name, forKey: .name)
                    try c.encode(buyer_id, forKey: .buyer_id)
                }
                enum Key: String, CodingKey { case name, buyer_id }
            }
            try await client.from("supplies").update(Patch(name: name, buyer_id: buyerID)).eq("id", value: id).execute()

        case .deleteSupply(let id):
            try await client.from("supplies").delete().eq("id", value: id).execute()

        case .addEvent(let event):
            let row = DB.Event(id: event.id, household_id: hid, title: event.title, start_at: event.start, end_at: event.end,
                               color: event.color.rawValue, repeat: event.repeat.rawValue,
                               repeat_until: event.repeatUntil.map(DayString.string), creator_id: event.creatorID)
            try await client.from("events").insert(row).execute()
            if !event.invites.isEmpty {
                let invites = event.invites.map { DB.Invite(household_id: hid, event_id: event.id, roommate_id: $0.roommateID, rsvp: $0.rsvp.text) }
                try await client.from("invites").insert(invites).execute()
            }

        case .updateEvent(let event):
            struct Patch: Encodable {
                var title: String; var start_at: Date; var end_at: Date; var color: String; var `repeat`: String; var repeat_until: String?
                func encode(to encoder: Encoder) throws {
                    var c = encoder.container(keyedBy: Key.self)
                    try c.encode(title, forKey: .title)
                    try c.encode(start_at, forKey: .start_at)
                    try c.encode(end_at, forKey: .end_at)
                    try c.encode(color, forKey: .color)
                    try c.encode(`repeat`, forKey: .repeat)
                    try c.encode(repeat_until, forKey: .repeat_until)
                }
                enum Key: String, CodingKey { case title, start_at, end_at, color, `repeat`, repeat_until }
            }
            let until = event.repeatUntil.map(DayString.string)
            // A room the event holds moves with it. The database refuses the move if it overlaps someone else's.
            struct Room: Encodable {
                var start_at: Date; var end_at: Date; var `repeat`: String; var repeat_until: String?
                func encode(to encoder: Encoder) throws {
                    var c = encoder.container(keyedBy: Key.self)
                    try c.encode(start_at, forKey: .start_at)
                    try c.encode(end_at, forKey: .end_at)
                    try c.encode(`repeat`, forKey: .repeat)
                    try c.encode(repeat_until, forKey: .repeat_until)
                }
                enum Key: String, CodingKey { case start_at, end_at, `repeat`, repeat_until }
            }
            try await client.from("reservations")
                .update(Room(start_at: event.start, end_at: event.end, repeat: event.repeat.rawValue, repeat_until: until))
                .eq("event_id", value: event.id).execute()
            try await client.from("events")
                .update(Patch(title: event.title, start_at: event.start, end_at: event.end, color: event.color.rawValue,
                              repeat: event.repeat.rawValue, repeat_until: until))
                .eq("id", value: event.id).execute()

        case .deleteEvent(let id):
            try await client.from("events").delete().eq("id", value: id).execute()

        case .rsvp(let eventID, let answer):
            try await client.from("invites").update(["rsvp": answer.text])
                .eq("event_id", value: eventID).eq("roommate_id", value: me).execute()

        case .requestTimeChange(let eventID, let start, let end, let message):
            try await client.from("time_changes")
                .insert(DB.TimeChange(household_id: hid, event_id: eventID, requester_id: me, proposed_start: start,
                                      proposed_end: end, message: message, status: "open"))
                .execute()

        case .answerTimeChange(let eventID, let accept):
            let open: [DB.TimeChange] = try await client.from("time_changes").select()
                .eq("event_id", value: eventID).eq("status", value: "open").execute().value
            if accept, let change = open.first {
                struct Patch: Encodable { var start_at: Date; var end_at: Date }
                try await client.from("events").update(Patch(start_at: change.proposed_start, end_at: change.proposed_end))
                    .eq("id", value: eventID).execute()
            }
            try await client.from("time_changes").update(["status": accept ? "accepted" : "declined"])
                .eq("event_id", value: eventID).eq("status", value: "open").execute()

        case .addReservation(let reservation):
            let row = DB.Reservation(id: reservation.id, household_id: hid, room: reservation.room.rawValue,
                                     start_at: reservation.start, end_at: reservation.end, repeat: reservation.repeat.rawValue,
                                     repeat_until: reservation.repeatUntil.map(DayString.string),
                                     roommate_id: reservation.roommateID, event_id: reservation.eventID)
            try await client.from("reservations").insert(row).execute()

        case .deleteReservation(let id):
            try await client.from("reservations").delete().eq("id", value: id).execute()

        case .requestTakeover(let reservationID, let message):
            try await client.from("takeovers")
                .insert(DB.Takeover(household_id: hid, reservation_id: reservationID, requester_id: me, message: message, status: "open"))
                .execute()

        case .answerTakeover(let reservationID, let accept):
            let open: [DB.Takeover] = try await client.from("takeovers").select()
                .eq("reservation_id", value: reservationID).eq("status", value: "open").execute().value
            if accept, let takeover = open.first {
                try await client.from("reservations").update(["roommate_id": takeover.requester_id])
                    .eq("id", value: reservationID).execute()
            }
            try await client.from("takeovers").update(["status": accept ? "accepted" : "declined"])
                .eq("reservation_id", value: reservationID).eq("status", value: "open").execute()

        case .setHome(let home):
            try await client.from("roommates").update(["is_home": home]).eq("id", value: me).execute()

        case .updateProfile(let name, let notifyChores, let notifyCalendar, let notifyMoney):
            struct Patch: Encodable {
                var name: String; var initials: String
                var notify_chores: Bool; var notify_calendar: Bool; var notify_money: Bool
            }
            let clean = name.trimmingCharacters(in: .whitespaces)
            let userID = try await client.auth.session.user.id
            try await client.from("profiles")
                .update(Patch(name: clean, initials: String(clean.prefix(1)).uppercased(),
                              notify_chores: notifyChores, notify_calendar: notifyCalendar, notify_money: notifyMoney))
                .eq("id", value: userID).execute()
        }
    }
}
