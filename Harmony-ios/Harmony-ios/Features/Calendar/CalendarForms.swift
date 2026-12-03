import SwiftUI

/// Combines a day with a time of day.
private func on(_ day: Date, at time: Date) -> Date {
    let cal = Calendar.current
    let parts = cal.dateComponents([.hour, .minute], from: time)
    return cal.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: day) ?? day
}

private func defaultTime(_ hour: Int) -> Date {
    Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
}

// MARK: - New event

/// Add an event, or edit one you made.
struct NewEventView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var day: Date
    /// The event being changed. Nil means this adds a new one. Invites and RSVPs stay as they are.
    var editing: Event? = nil

    @State private var title = ""
    @State private var date = Date.now
    @State private var startTime = defaultTime(18)
    @State private var endTime = defaultTime(19)
    @State private var color = EventColor.brand
    @State private var repeatRule = Repeat.none
    @State private var hasEndDate = false
    @State private var repeatUntil = Date.now.addingTimeInterval(30 * 24 * 3600)
    @State private var invited: Set<UUID> = []
    @State private var reservesRoom = false
    @State private var room = Room.livingRoom

    private var start: Date { on(date, at: startTime) }
    private var end: Date { on(date, at: endTime) }

    private var reservation: Reservation {
        Reservation(id: UUID(), room: room, start: start, end: end, repeat: repeatRule, repeatUntil: hasEndDate ? repeatUntil : nil, roommateID: store.meID)
    }

    /// The room this event already holds, when editing one that reserved a room.
    private var linkedReservation: Reservation? {
        guard let editing else { return nil }
        return store.snapshot.reservations.first { $0.eventID == editing.id }
    }

    private var conflict: Reservation? {
        if var linked = linkedReservation {
            linked.start = start
            linked.end = end
            linked.repeat = repeatRule
            linked.repeatUntil = hasEndDate ? repeatUntil : nil
            return Recurrence.conflict(for: linked, in: store.snapshot.reservations)
        }
        return reservesRoom ? Recurrence.conflict(for: reservation, in: store.snapshot.reservations) : nil
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && end > start && conflict == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What’s happening?", text: $title)
                    Picker("Color", selection: $color) {
                        ForEach(EventColor.allCases) { c in
                            Label { Text(c.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(c.color) }.tag(c)
                        }
                    }
                }
                Section("When") {
                    DatePicker("Day", selection: $date, displayedComponents: .date)
                    DatePicker("Starts", selection: $startTime, displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: $endTime, displayedComponents: .hourAndMinute)
                    if end <= start {
                        Text("It has to end after it starts.").font(.footnote).foregroundStyle(Color.rose)
                    }
                    Picker("Repeat", selection: $repeatRule) {
                        ForEach(Repeat.allCases) { Text($0.title).tag($0) }
                    }
                    if repeatRule != .none {
                        Toggle("End date", isOn: $hasEndDate)
                        if hasEndDate { DatePicker("Until", selection: $repeatUntil, in: date..., displayedComponents: .date) }
                    }
                }
                if editing == nil {
                Section("Invite") {
                    ForEach(store.others) { roommate in
                        Button {
                            if invited.contains(roommate.id) { invited.remove(roommate.id) } else { invited.insert(roommate.id) }
                        } label: {
                            HStack {
                                AvatarView(roommate: roommate, size: 28)
                                Text(roommate.name).foregroundStyle(Color.ink)
                                Spacer()
                                if invited.contains(roommate.id) { Image(systemName: "checkmark").foregroundStyle(Color.brand) }
                            }
                        }
                    }
                    if store.others.isEmpty { Text("Invite roommates to your household first.").foregroundStyle(Color.inkMuted) }
                }
                Section {
                    Toggle("Reserve a room for it", isOn: $reservesRoom.animation())
                    if reservesRoom {
                        Picker("Room", selection: $room) {
                            ForEach(Room.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                        }
                    }
                    if let conflict {
                        ConflictNotice(other: conflict)
                    }
                }
                } else if let linkedReservation {
                    Section {
                        Label("Holds the \(linkedReservation.room.title.lowercased()); it moves with the event.", systemImage: linkedReservation.room.symbol)
                            .font(.subheadline)
                        if let conflict {
                            ConflictNotice(other: conflict)
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "New event" : "Edit event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(editing == nil ? "Add" : "Save", action: save).disabled(!canSave) }
            }
            .onAppear {
                date = day
                if let event = editing {
                    title = event.title
                    date = event.start
                    startTime = event.start
                    endTime = event.end
                    color = event.color
                    repeatRule = event.repeat
                    hasEndDate = event.repeatUntil != nil
                    if let until = event.repeatUntil { repeatUntil = until }
                }
            }
        }
    }

    private func save() {
        if var event = editing {
            event.title = title.trimmingCharacters(in: .whitespaces)
            event.start = start
            event.end = end
            event.color = color
            event.repeat = repeatRule
            event.repeatUntil = repeatRule == .none || !hasEndDate ? nil : repeatUntil
            if store.send(.updateEvent(event)) { dismiss() }
            return
        }
        let event = Event(id: UUID(), title: title.trimmingCharacters(in: .whitespaces), start: start, end: end, color: color,
                          repeat: repeatRule, repeatUntil: hasEndDate ? repeatUntil : nil, creatorID: store.meID,
                          invites: invited.map { Invite(roommateID: $0) }, timeChange: nil)
        if reservesRoom {
            var linked = reservation
            linked.eventID = event.id
            guard store.send(.addReservation(linked)) else { return }
        }
        store.send(.addEvent(event))
        dismiss()
    }
}

// MARK: - New reservation

struct NewReservationView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var day: Date

    @State private var room = Room.bathroom
    @State private var date = Date.now
    @State private var startTime = defaultTime(8)
    @State private var endTime = Calendar.current.date(bySettingHour: 8, minute: 30, second: 0, of: .now) ?? .now
    @State private var repeatRule = Repeat.none

    private var candidate: Reservation {
        Reservation(id: UUID(), room: room, start: on(date, at: startTime), end: on(date, at: endTime), repeat: repeatRule, roommateID: store.meID)
    }

    private var conflict: Reservation? { Recurrence.conflict(for: candidate, in: store.snapshot.reservations) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Room") {
                    Picker("Room", selection: $room) {
                        ForEach(Room.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("When") {
                    DatePicker("Day", selection: $date, displayedComponents: .date)
                    DatePicker("From", selection: $startTime, displayedComponents: .hourAndMinute)
                    DatePicker("To", selection: $endTime, displayedComponents: .hourAndMinute)
                    Picker("Repeat", selection: $repeatRule) {
                        ForEach(Repeat.allCases) { Text($0.title).tag($0) }
                    }
                }
                if let conflict {
                    Section { ConflictNotice(other: conflict) }
                }
            }
            .navigationTitle("Reserve a room")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Reserve") {
                        if store.send(.addReservation(candidate)) { dismiss() }
                    }
                    .disabled(conflict != nil || candidate.end <= candidate.start)
                }
            }
            .onAppear { date = day }
        }
    }
}

/// Shows the reservation that's in the way.
struct ConflictNotice: View {
    @Environment(HouseholdStore.self) private var store
    var other: Reservation

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.rose)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(store.name(other.roommateID)) already has the \(other.room.title.lowercased())")
                    .font(.subheadline.weight(.bold))
                Text("\(other.start.formatted(date: .omitted, time: .shortened)) – \(other.end.formatted(date: .omitted, time: .shortened))\(other.repeat == .none ? "" : " · \(other.repeat.title.lowercased())")")
                    .font(.footnote)
                    .foregroundStyle(Color.inkMuted)
            }
        }
    }
}

// MARK: - Event details

struct EventDetailView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var eventID: UUID

    @State private var askingToMove = false
    @State private var editingEvent = false
    @State private var newStart = Date.now
    @State private var newEnd = Date.now
    @State private var message = ""

    var body: some View {
        NavigationStack {
            if let event = store.snapshot.events.first(where: { $0.id == eventID }) {
                content(event)
            } else {
                ContentUnavailableView("Event deleted", systemImage: "calendar.badge.minus")
            }
        }
    }

    private func content(_ event: Event) -> some View {
        let mine = event.creatorID == store.meID
        let myInvite = event.invites.first { $0.roommateID == store.meID }
        return Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(event.title).headline(.title2)
                    Label("\(event.start.formatted(.dateTime.weekday(.wide).month().day())) · \(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(Color.inkMuted)
                    if event.repeat != .none {
                        Label(event.repeat.title, systemImage: "repeat").font(.subheadline).foregroundStyle(Color.inkMuted)
                    }
                }
                .listRowBackground(event.color.color.opacity(0.14))
            }

            Section("Who’s coming") {
                row(store.roommate(event.creatorID), detail: "Organizer")
                ForEach(event.invites, id: \.roommateID) { invite in
                    row(store.roommate(invite.roommateID), detail: rsvpText(invite.rsvp))
                }
            }

            if let myInvite {
                Section("Are you going?") {
                    Picker("RSVP", selection: Binding(get: { myInvite.rsvp }, set: { store.send(.rsvp(eventID: event.id, answer: $0)) })) {
                        Text("Going").tag(RSVP.yes)
                        Text("Can’t").tag(RSVP.no)
                    }
                    .pickerStyle(.segmented)
                }
            }

            if let change = event.timeChange, change.status == .open {
                Section("Time change") {
                    Text("\(store.name(change.requesterID)) asked to move it to \(change.proposedStart.formatted(date: .omitted, time: .shortened)) – \(change.proposedEnd.formatted(date: .omitted, time: .shortened))")
                    if let note = change.message { Text("“\(note)”").foregroundStyle(Color.inkMuted) }
                    if mine {
                        HStack {
                            Button("Decline") { store.send(.answerTimeChange(eventID: event.id, accept: false)) }.buttonStyle(.pillOutline)
                            Spacer()
                            Button("Approve") { store.send(.answerTimeChange(eventID: event.id, accept: true)) }.buttonStyle(.pill)
                        }
                    }
                }
            } else if !mine {
                Section {
                    if askingToMove {
                        DatePicker("New start", selection: $newStart, displayedComponents: .hourAndMinute)
                        DatePicker("New end", selection: $newEnd, displayedComponents: .hourAndMinute)
                        TextField("Why? (optional)", text: $message)
                        Button("Send request") {
                            let start = on(event.start, at: newStart)
                            let end = on(event.start, at: newEnd)
                            store.send(.requestTimeChange(eventID: event.id, start: start, end: end, message: message.isEmpty ? nil : message))
                            askingToMove = false
                        }
                        .disabled(on(event.start, at: newEnd) <= on(event.start, at: newStart))
                    } else {
                        Button("Ask to move it", systemImage: "clock.arrow.circlepath") {
                            newStart = event.start
                            newEnd = event.end
                            askingToMove = true
                        }
                    }
                } footer: {
                    Text("\(store.name(event.creatorID)) decides whether to accept.")
                }
            }

            if mine {
                Section {
                    Button("Edit event", systemImage: "pencil") { editingEvent = true }
                    Button("Delete event", systemImage: "trash", role: .destructive) {
                        store.send(.deleteEvent(eventID: event.id))
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $editingEvent) { NewEventView(day: event.start, editing: event) }
        .navigationTitle("Event")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }

    private func rsvpText(_ rsvp: RSVP) -> String {
        switch rsvp {
        case .pending: "Hasn’t answered"
        case .yes: "Going"
        case .no: "Can’t make it"
        }
    }

    private func row(_ roommate: Roommate?, detail: String) -> some View {
        HStack {
            AvatarView(roommate: roommate, size: 28)
            Text(roommate.map { $0.id == store.meID ? "You" : $0.name } ?? "A former roommate")
            Spacer()
            Text(detail).font(.footnote).foregroundStyle(Color.inkMuted)
        }
    }
}

// MARK: - Reservation details

struct ReservationDetailView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var reservationID: UUID
    @State private var message = ""

    var body: some View {
        NavigationStack {
            if let reservation = store.snapshot.reservations.first(where: { $0.id == reservationID }) {
                let mine = reservation.roommateID == store.meID
                Form {
                    Section {
                        Label("\(reservation.room.title) · \(store.name(reservation.roommateID))", systemImage: reservation.room.symbol)
                            .font(.headline)
                        Text("\(reservation.start.formatted(date: .omitted, time: .shortened)) – \(reservation.end.formatted(date: .omitted, time: .shortened))\(reservation.repeat == .none ? "" : " · \(reservation.repeat.title.lowercased())")")
                            .foregroundStyle(Color.inkMuted)
                    }
                    if let takeover = reservation.takeover, takeover.status == .open {
                        Section("Takeover request") {
                            Text("\(store.name(takeover.requesterID)) asked for this time.")
                            if let note = takeover.message { Text("“\(note)”").foregroundStyle(Color.inkMuted) }
                            if mine {
                                HStack {
                                    Button("Decline") { store.send(.answerTakeover(reservationID: reservation.id, accept: false)) }.buttonStyle(.pillOutline)
                                    Spacer()
                                    Button("Hand it over") { store.send(.answerTakeover(reservationID: reservation.id, accept: true)) }.buttonStyle(.pill)
                                }
                            }
                        }
                    } else if !mine {
                        Section {
                            TextField("Message (optional)", text: $message)
                            Button("Ask for it", systemImage: "hand.raised.fill") {
                                store.send(.requestTakeover(reservationID: reservation.id, message: message.isEmpty ? nil : message))
                            }
                        } footer: {
                            Text("If \(store.name(reservation.roommateID)) accepts, it becomes yours at the same time.")
                        }
                    }
                    if mine {
                        Section {
                            Button("Cancel reservation", systemImage: "trash", role: .destructive) {
                                store.send(.deleteReservation(reservationID: reservation.id))
                                dismiss()
                            }
                        }
                    }
                }
                .navigationTitle("Reservation")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            } else {
                ContentUnavailableView("Reservation cancelled", systemImage: "key.slash")
            }
        }
    }
}
