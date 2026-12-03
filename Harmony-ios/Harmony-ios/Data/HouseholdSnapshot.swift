import Foundation

/// Everything one household tracks, as one value. The screens read from this.
nonisolated struct HouseholdSnapshot: Hashable {
    var household: Household
    var roommates: [Roommate]
    var chores: [Chore] = []
    var slices: [Slice] = []
    var checkOffs: [WheelCheckOff] = []
    var wheelChanges: [WheelChange] = []
    var complaints: [Complaint] = []
    var bills: [Bill] = []
    var supplies: [Supply] = []
    var events: [Event] = []
    var reservations: [Reservation] = []
}

/// Every change a roommate can make. The in-memory repository applies them directly.
/// The Supabase repository will turn each one into a database call.
nonisolated enum HouseholdAction: Hashable {
    // Chores
    case addChore(Chore)
    /// Replaces a chore's details (title, room, due date, owner, privacy). Done state is left as it was.
    case updateChore(Chore)
    case setChoreDone(choreID: UUID, done: Bool)
    case deleteChore(choreID: UUID)

    // Chore wheel
    case setWheelChoreChecked(wheelChoreID: UUID, turn: Int, checked: Bool)
    case proposeWheelChange(WheelChange.Kind)
    case vote(changeID: UUID, approve: Bool)

    // Complaints
    case fileComplaint(target: Complaint.Target, text: String)
    case resolveComplaint(complaintID: UUID)
    case withdrawComplaint(complaintID: UUID)

    // Bills
    case addBill(Bill)
    /// The payer changes a bill's title, kind, amount or due date. A new amount is split again between the same roommates.
    case updateBill(billID: UUID, title: String, kind: BillKind, amount: Decimal, dueDate: Date)
    case deleteBill(billID: UUID)
    case settleShare(billID: UUID, shareID: UUID)

    // Supplies
    case addSupply(name: String, buyerID: UUID?)
    case markSupplyBought(supplyID: UUID)
    case updateSupply(supplyID: UUID, name: String, buyerID: UUID?)
    case deleteSupply(supplyID: UUID)

    // Calendar
    case addEvent(Event)
    /// The creator changes an event's title, time, color or repeat. Invites and RSVPs are kept.
    case updateEvent(Event)
    case deleteEvent(eventID: UUID)
    case rsvp(eventID: UUID, answer: RSVP)
    case requestTimeChange(eventID: UUID, start: Date, end: Date, message: String?)
    case answerTimeChange(eventID: UUID, accept: Bool)
    case addReservation(Reservation)
    case deleteReservation(reservationID: UUID)
    case requestTakeover(reservationID: UUID, message: String?)
    case answerTakeover(reservationID: UUID, accept: Bool)

    // People
    case setHome(Bool)
    /// Changes your own name (and initials) everywhere it shows. Notification settings ride along to the profile.
    case updateProfile(name: String, notifyChores: Bool, notifyCalendar: Bool, notifyMoney: Bool)
}

nonisolated enum HouseholdError: LocalizedError, Equatable {
    case reservationConflict(Reservation)
    case notAllowed(String)

    var errorDescription: String? {
        switch self {
        case .reservationConflict(let other):
            "The \(other.room.title.lowercased()) is already reserved \(other.start.formatted(date: .omitted, time: .shortened))–\(other.end.formatted(date: .omitted, time: .shortened))."
        case .notAllowed(let reason):
            reason
        }
    }
}

extension HouseholdSnapshot {
    var currentRoommates: [Roommate] { ChoreWheel.wheelOrder(roommates) }

    func turn(now: Date) -> Int {
        ChoreWheel.turnIndex(frequency: household.wheelFrequency, start: household.wheelStartDate, now: now)
    }

    /// Applies one roommate's change. Throws when the household's rules say no.
    mutating func apply(_ action: HouseholdAction, by me: UUID, now: Date) throws {
        switch action {
        case .addChore(let chore):
            var chore = chore
            if chore.isPrivate { chore.ownerID = me }
            chores.append(chore)

        case .updateChore(let chore):
            guard let i = chores.firstIndex(where: { $0.id == chore.id }) else { return }
            guard chores[i].creatorID == me else { throw HouseholdError.notAllowed("Only the roommate who added a chore can edit it.") }
            var updated = chore
            if updated.isPrivate { updated.ownerID = me }
            updated.isDone = chores[i].isDone
            updated.doneAt = chores[i].doneAt
            chores[i] = updated

        case .setChoreDone(let id, let done):
            guard let i = chores.firstIndex(where: { $0.id == id }) else { return }
            chores[i].isDone = done
            chores[i].doneAt = done ? now : nil

        case .deleteChore(let id):
            chores.removeAll { $0.id == id }

        case .setWheelChoreChecked(let wheelChoreID, let turn, let checked):
            checkOffs.removeAll { $0.wheelChoreID == wheelChoreID && $0.turnIndex == turn }
            if checked {
                checkOffs.append(WheelCheckOff(id: UUID(), wheelChoreID: wheelChoreID, turnIndex: turn, roommateID: me, checkedAt: now))
            }

        case .proposeWheelChange(let kind):
            let change = WheelChange(id: UUID(), kind: kind, proposerID: me, createdAt: now, votes: [me: true])
            wheelChanges.append(change)
            settle(changeID: change.id, now: now)

        case .vote(let changeID, let approve):
            guard let i = wheelChanges.firstIndex(where: { $0.id == changeID }) else { return }
            wheelChanges[i] = ChoreWheel.cast(approve, by: me, on: wheelChanges[i], currentRoommateIDs: Set(currentRoommates.map(\.id)), now: now)
            settle(changeID: changeID, now: now)

        case .fileComplaint(let target, let text):
            // Only one open complaint per chore: filing again adds a +1.
            if let i = complaints.firstIndex(where: { $0.target == target && !$0.isResolved }) {
                complaints[i].plusOnes += 1
            } else {
                complaints.append(Complaint(id: UUID(), target: target, text: text, createdAt: now, isMine: true))
            }

        case .resolveComplaint(let id):
            guard let i = complaints.firstIndex(where: { $0.id == id }) else { return }
            complaints[i].isResolved = true

        case .withdrawComplaint(let id):
            guard let complaint = complaints.first(where: { $0.id == id }) else { return }
            guard complaint.isMine else { throw HouseholdError.notAllowed("Only the person who filed it can withdraw it.") }
            complaints.removeAll { $0.id == id }

        case .addBill(let bill):
            bills.append(bill)

        case .updateBill(let id, let title, let kind, let amount, let dueDate):
            guard let b = bills.firstIndex(where: { $0.id == id }) else { return }
            guard bills[b].payerID == me else { throw HouseholdError.notAllowed("Only the roommate who paid can edit this bill.") }
            if amount != bills[b].amount {
                let othersPaid = bills[b].shares.contains { $0.roommateID != bills[b].payerID && $0.isSettled }
                guard !othersPaid else {
                    throw HouseholdError.notAllowed("Someone already paid their share, so the amount can’t change. You can still edit the other details.")
                }
                let fresh = Money.evenShares(amount: amount, between: bills[b].shares.map(\.roommateID), payerID: bills[b].payerID, now: now)
                // Keep each share's id so the database updates the same rows.
                for (i, share) in bills[b].shares.enumerated() {
                    if let match = fresh.first(where: { $0.roommateID == share.roommateID }) {
                        bills[b].shares[i].amount = match.amount
                    }
                }
                bills[b].amount = amount
            }
            bills[b].title = title
            bills[b].kind = kind
            bills[b].dueDate = dueDate

        case .deleteBill(let id):
            guard let bill = bills.first(where: { $0.id == id }) else { return }
            guard bill.payerID == me else { throw HouseholdError.notAllowed("Only the roommate who paid can delete this bill.") }
            bills.removeAll { $0.id == id }

        case .settleShare(let billID, let shareID):
            guard let b = bills.firstIndex(where: { $0.id == billID }),
                  let s = bills[b].shares.firstIndex(where: { $0.id == shareID }) else { return }
            let share = bills[b].shares[s]
            let owner = roommates.first { $0.id == share.roommateID }
            let allowed = share.roommateID == me || bills[b].payerID == me || owner?.isFormer == true
            guard allowed else { throw HouseholdError.notAllowed("Only the payer or the person who owes can settle this share.") }
            bills[b].shares[s].isSettled = true
            bills[b].shares[s].settledAt = now

        case .addSupply(let name, let buyerID):
            supplies.append(Supply(id: UUID(), name: name, buyerID: buyerID, createdAt: now))

        case .markSupplyBought(let id):
            guard let i = supplies.firstIndex(where: { $0.id == id }) else { return }
            supplies[i].isBought = true
            supplies[i].boughtAt = now
            supplies[i].buyerID = me

        case .updateSupply(let id, let name, let buyerID):
            guard let i = supplies.firstIndex(where: { $0.id == id }) else { return }
            supplies[i].name = name
            supplies[i].buyerID = buyerID

        case .deleteSupply(let id):
            supplies.removeAll { $0.id == id }

        case .addEvent(let event):
            events.append(event)

        case .updateEvent(let event):
            guard let e = events.firstIndex(where: { $0.id == event.id }) else { return }
            guard events[e].creatorID == me else { throw HouseholdError.notAllowed("Only the roommate who made this event can edit it.") }
            // If the event holds a room, the reservation moves with it, so it can't land on someone else's.
            if let r = reservations.firstIndex(where: { $0.eventID == event.id }) {
                var moved = reservations[r]
                moved.start = event.start
                moved.end = event.end
                moved.repeat = event.repeat
                moved.repeatUntil = event.repeatUntil
                if let other = Recurrence.conflict(for: moved, in: reservations) {
                    throw HouseholdError.reservationConflict(other)
                }
                reservations[r] = moved
            }
            var updated = event
            updated.invites = events[e].invites
            updated.timeChange = events[e].timeChange
            updated.creatorID = events[e].creatorID
            events[e] = updated

        case .deleteEvent(let id):
            events.removeAll { $0.id == id }
            reservations.removeAll { $0.eventID == id }

        case .rsvp(let eventID, let answer):
            guard let e = events.firstIndex(where: { $0.id == eventID }),
                  let v = events[e].invites.firstIndex(where: { $0.roommateID == me }) else { return }
            events[e].invites[v].rsvp = answer

        case .requestTimeChange(let eventID, let start, let end, let message):
            guard let e = events.firstIndex(where: { $0.id == eventID }) else { return }
            guard events[e].timeChange?.status != .open else { throw HouseholdError.notAllowed("Someone already asked to move this event.") }
            events[e].timeChange = TimeChange(requesterID: me, proposedStart: start, proposedEnd: end, message: message)

        case .answerTimeChange(let eventID, let accept):
            guard let e = events.firstIndex(where: { $0.id == eventID }), let change = events[e].timeChange else { return }
            guard events[e].creatorID == me else { throw HouseholdError.notAllowed("Only the event’s creator can answer.") }
            if accept {
                events[e].start = change.proposedStart
                events[e].end = change.proposedEnd
            }
            events[e].timeChange = nil

        case .addReservation(let reservation):
            if let other = Recurrence.conflict(for: reservation, in: reservations) {
                throw HouseholdError.reservationConflict(other)
            }
            reservations.append(reservation)

        case .deleteReservation(let id):
            reservations.removeAll { $0.id == id }

        case .requestTakeover(let id, let message):
            guard let r = reservations.firstIndex(where: { $0.id == id }) else { return }
            guard reservations[r].takeover?.status != .open else { throw HouseholdError.notAllowed("Someone already asked for this reservation.") }
            reservations[r].takeover = Takeover(requesterID: me, message: message)

        case .answerTakeover(let id, let accept):
            guard let r = reservations.firstIndex(where: { $0.id == id }), let takeover = reservations[r].takeover else { return }
            guard reservations[r].roommateID == me else { throw HouseholdError.notAllowed("Only the person who reserved it can answer.") }
            if accept { reservations[r].roommateID = takeover.requesterID }
            reservations[r].takeover = nil

        case .setHome(let home):
            guard let i = roommates.firstIndex(where: { $0.id == me }) else { return }
            roommates[i].isHome = home

        case .updateProfile(let name, _, _, _):
            let clean = name.trimmingCharacters(in: .whitespaces)
            guard !clean.isEmpty else { throw HouseholdError.notAllowed("Your name can’t be empty.") }
            guard let i = roommates.firstIndex(where: { $0.id == me }) else { return }
            roommates[i].name = clean
            roommates[i].initials = String(clean.prefix(1)).uppercased()
        }
    }

    /// Once a wheel change is applied, the wheel actually changes.
    private mutating func settle(changeID: UUID, now: Date) {
        guard let i = wheelChanges.firstIndex(where: { $0.id == changeID }) else { return }
        // A single current roommate has nobody else to ask.
        if wheelChanges[i].status == .open, currentRoommates.allSatisfy({ wheelChanges[i].votes[$0.id] == true }) {
            wheelChanges[i].status = .applied
        }
        guard wheelChanges[i].status == .applied else { return }
        switch wheelChanges[i].kind {
        case .addWheelChore(let sliceID, let title, let symbol):
            if let s = slices.firstIndex(where: { $0.id == sliceID }) {
                slices[s].wheelChores.append(WheelChore(id: UUID(), title: title, symbol: symbol))
            }
        case .removeWheelChore(let wheelChoreID):
            for s in slices.indices { slices[s].wheelChores.removeAll { $0.id == wheelChoreID } }
        case .changeFrequency(let frequency):
            household.wheelFrequency = frequency
            household.wheelStartDate = Calendar.current.startOfDay(for: now)
        }
    }
}
